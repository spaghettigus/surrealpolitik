import Foundation
import GameCore
import GameWire
import Logging
import Synchronization

public enum RoomRegistryError: Error, Equatable, Sendable {
  case draining
  case notAPlayer
}

/// The live rooms on this server.
///
/// Creating a match and taking one over both run as one in-flight task per match, so callers that
/// ask for the same match meanwhile wait for that task instead of bumping the epoch again.
public actor RoomRegistry<C: Clock> where C.Duration == Duration {
  public typealias Room = MatchRoomActor<C>

  private let store: any MatchStore
  private let clock: C
  private let config: ConnectionConfig
  private let instanceId: UUID
  private let logger: Logger
  private var rooms: [UUID: Room] = [:]
  private var matchIdByUser: [UUID: UUID] = [:]
  private var inFlight: [UUID: Task<Room, any Error>] = [:]
  private var isDraining = false
  private var rematchCoordinator: RematchCoordinatorActor<C>?
  private let liveRoomCount = Atomic<Int>(0)

  /// Synchronous count of live rooms held by this instance (used by `/healthz/live` drain checks).
  public nonisolated var activeRoomCount: Int { liveRoomCount.load(ordering: .acquiring) }

  public init(
    store: any MatchStore, clock: C, config: ConnectionConfig, instanceId: UUID, logger: Logger
  ) {
    self.store = store
    self.clock = clock
    self.config = config
    self.instanceId = instanceId
    self.logger = logger
  }

  public func setRematchCoordinator(_ coordinator: RematchCoordinatorActor<C>) {
    rematchCoordinator = coordinator
  }

  // MARK: - Rooms

  /// Commits a new human match (W0), then opens its room and sends `matchFound` to both players.
  public func createRoom(
    rules: RuleSet = .v6Online,
    schedule: TopicSchedule, playerOne: NewMatchPlayer, playerTwo: NewMatchPlayer,
    looks: (CandidateLook, CandidateLook),
    channels: (any OutboundChannel, any OutboundChannel),
    stageHostSeat: PlayerSeat? = nil,
    stageLooks: (StageLook, StageLook) = (.standardBroadsheet, .standardBroadsheet),
    seriesState: RematchSeriesState? = nil,
    matchOrigin: MatchOrigin = .publicQueue,
    electionContext: PersistedElectionContext? = nil,
    friendEfficiencyBps: Int = 10_000,
    standingsSnapshotId: Int64? = nil,
    p1PartyMultRank: Int? = nil,
    p2PartyMultRank: Int? = nil
  ) async throws -> Room {
    let seriesUUID = seriesState.flatMap { UUID(uuidString: $0.seriesId) } ?? UUID()
    let resolvedSeries =
      seriesState ?? RematchSeriesState.start(seriesId: seriesUUID.uuidString.lowercased())
    let input = NewMatchInput(
      matchId: UUID(), ownerInstance: instanceId, rules: rules, schedule: schedule,
      playerOne: playerOne, playerTwo: playerTwo, stageHostSeat: stageHostSeat,
      seriesId: seriesUUID, seriesGame: resolvedSeries.gameNumber,
      stakesMultiplier: resolvedSeries.stakesMultiplier, isComputerMatch: false,
      matchOrigin: matchOrigin, electionContext: electionContext,
      friendEfficiencyBps: friendEfficiencyBps, standingsSnapshotId: standingsSnapshotId,
      p1PartyMultRank: p1PartyMultRank, p2PartyMultRank: p2PartyMultRank,
      introMs: config.introMs, revealMs: config.revealMs, graceMs: config.graceMs)

    let p1Card =
      if let uid = playerOne.userId {
        (try? await store.loadPlayerReportCard(userId: uid)).map(WirePlayerReportCard.init(from:))
      } else {
        WirePlayerReportCard?.none
      }
    let p2Card =
      if let uid = playerTwo.userId {
        (try? await store.loadPlayerReportCard(userId: uid)).map(WirePlayerReportCard.init(from:))
      } else {
        WirePlayerReportCard?.none
      }

    let seats = RoomSeats(
      p1UserId: playerOne.userId, p2UserId: playerTwo.userId, p1Look: looks.0, p2Look: looks.1,
      p1Username: playerOne.username, p2Username: playerTwo.username,
      stageHostSeat: stageHostSeat, p1StageLook: stageLooks.0, p2StageLook: stageLooks.1,
      p1ComputerDifficulty: playerOne.computerDifficulty,
      p2ComputerDifficulty: playerTwo.computerDifficulty,
      series: resolvedSeries, p1ReportCard: p1Card, p2ReportCard: p2Card,
      p1PartyId: playerOne.partyId, p2PartyId: playerTwo.partyId,
      matchOrigin: matchOrigin,
      rematchP1Bases: playerOne.bases, rematchP2Bases: playerTwo.bases,
      rematchP1PartyBases: playerOne.partyBases, rematchP2PartyBases: playerTwo.partyBases)
    let coordinator = rematchCoordinator
    return try await run(input.matchId) { [self] in
      let created = try await store.createMatch(input)
      var resolvedSeats = seats
      resolvedSeats.p1ElectionBanner = created.p1ElectionBanner
      resolvedSeats.p2ElectionBanner = created.p2ElectionBanner
      let room = try makeRoom(
        matchId: created.matchId, epoch: created.roomEpoch,
        state: MatchState(
          p1Bases: created.p1Bases, p2Bases: created.p2Bases, rules: input.rules,
          schedule: input.schedule,
          p1PartyId: created.p1PartyId, p2PartyId: created.p2PartyId,
          p1PartyBases: created.p1PartyBases, p2PartyBases: created.p2PartyBases),
        seats: resolvedSeats, revealMs: input.revealMs, graceMs: input.graceMs,
        window: StoredTurnWindow(
          txnNow: created.txnNow, openedAt: created.openedAt, deadlineAt: created.deadlineAt),
        matchStartedAt: created.txnNow,
        seatChannels: [.playerOne: channels.0, .playerTwo: channels.1],
        rematchCoordinator: coordinator)
      // Before `matchFound` goes out: the client may act on it at once.
      await publish(room)
      await room.open()
      return room
    }
  }

  /// Commits a server-hosted computer fallback match (W0) and opens its room for the human player.
  public func createComputerRoom(
    rules: RuleSet = .v6Online,
    schedule: TopicSchedule,
    human: NewMatchPlayer,
    humanLook: CandidateLook,
    humanStageLook: StageLook = .standardBroadsheet,
    humanChannel: any OutboundChannel,
    difficulty: ComputerMatchDifficulty,
    stageHostSeat: PlayerSeat? = nil
  ) async throws -> Room {
    var rng = SystemRandomNumberGenerator()
    var computerBasesMap: [TopicCategory: Ideology] = [:]
    for category in TopicCategory.allCases {
      computerBasesMap[category] = Ideology.allCases.randomElement(using: &rng) ?? .moderate
    }
    let computerBases = CategoryBaseProfile(bases: computerBasesMap)
    let computerParty = PoliticalPartyCatalog.bestMatch(for: computerBases)
    let computerPartyBases = computerParty.platformProfile(for: computerBases)
    let computerLook: CandidateLook =
      switch difficulty {
      case .easy: .octopusDiva
      case .medium: .boarMagnate
      case .hard: .vultureSenator
      }
    let computerName = MatchStatsHelper.computerStageName(for: difficulty)
    let computerPlayer = NewMatchPlayer(
      userId: nil,
      bases: computerBases,
      look: computerLook,
      eloBefore: nil,
      username: computerName,
      stageLook: .standardBroadsheet,
      computerDifficulty: difficulty,
      partyId: computerParty.id,
      partyBases: computerPartyBases
    )
    let input = NewMatchInput(
      matchId: UUID(), ownerInstance: instanceId, rules: rules, schedule: schedule,
      playerOne: human, playerTwo: computerPlayer, stageHostSeat: stageHostSeat,
      seriesId: nil, seriesGame: 1, stakesMultiplier: 1, isComputerMatch: true,
      introMs: config.introMs, revealMs: config.revealMs, graceMs: config.graceMs)
    let seats = RoomSeats(
      p1UserId: human.userId, p2UserId: nil, p1Look: humanLook, p2Look: computerLook,
      p1Username: human.username, p2Username: computerName,
      stageHostSeat: stageHostSeat, p1StageLook: humanStageLook, p2StageLook: .standardBroadsheet,
      p1ComputerDifficulty: nil, p2ComputerDifficulty: difficulty,
      series: nil, p1ReportCard: nil, p2ReportCard: nil,
      p1PartyId: human.partyId, p2PartyId: computerParty.id,
      matchOrigin: .computerFallback)
    return try await run(input.matchId) { [self] in
      let created = try await store.createMatch(input)
      var resolvedSeats = seats
      resolvedSeats.p1ElectionBanner = created.p1ElectionBanner
      resolvedSeats.p2ElectionBanner = created.p2ElectionBanner
      let room = try makeRoom(
        matchId: created.matchId, epoch: created.roomEpoch,
        state: MatchState(
          p1Bases: created.p1Bases, p2Bases: created.p2Bases, rules: input.rules,
          schedule: input.schedule,
          p1PartyId: created.p1PartyId, p2PartyId: created.p2PartyId,
          p1PartyBases: created.p1PartyBases, p2PartyBases: created.p2PartyBases),
        seats: resolvedSeats, revealMs: input.revealMs, graceMs: input.graceMs,
        window: StoredTurnWindow(
          txnNow: created.txnNow, openedAt: created.openedAt, deadlineAt: created.deadlineAt),
        matchStartedAt: created.txnNow,
        seatChannels: [.playerOne: humanChannel],
        rematchCoordinator: nil)
      await publish(room)
      await room.open()
      return room
    }
  }

  /// The local room, or one rebuilt from Postgres by taking the match over.
  public func roomForReconnect(matchId: UUID) async throws -> Room {
    if let room = rooms[matchId] { return room }
    if let task = inFlight[matchId] { return try await task.value }
    let coordinator = rematchCoordinator
    return try await run(matchId) { [self] in
      let taken = try await store.takeoverMatch(
        matchId: matchId, newOwnerInstance: instanceId, resumeWindowMs: config.resumeWindowMs)
      var builtSeats = Self.seats(in: taken.bundle)
      if !builtSeats.isComputerMatch {
        if let p1Id = builtSeats.p1UserId {
          builtSeats.p1ReportCard = (try? await store.loadPlayerReportCard(userId: p1Id))
            .map(WirePlayerReportCard.init(from:))
        }
        if let p2Id = builtSeats.p2UserId {
          builtSeats.p2ReportCard = (try? await store.loadPlayerReportCard(userId: p2Id))
            .map(WirePlayerReportCard.init(from:))
        }
      }
      let room = try makeRoom(
        matchId: matchId, epoch: taken.newEpoch, state: taken.rebuiltState,
        seats: builtSeats, revealMs: taken.bundle.revealMs,
        graceMs: taken.bundle.graceMs,
        window: StoredTurnWindow(
          txnNow: taken.txnNow, openedAt: taken.openTurnOpenedAt,
          deadlineAt: taken.openTurnDeadlineAt),
        matchStartedAt: taken.bundle.startedAt ?? taken.txnNow,
        rematchCoordinator: builtSeats.isComputerMatch ? nil : coordinator)
      await publish(room)
      await room.resume()
      return room
    }
  }

  private func run(
    _ matchId: UUID, _ build: @escaping @Sendable () async throws -> Room
  ) async throws -> Room {
    guard !isDraining else { throw RoomRegistryError.draining }
    let task = Task { [self] in
      // `build` publishes the room itself. Publishing again here could bring back one that has
      // already finished.
      defer { inFlight[matchId] = nil }
      return try await build()
    }
    inFlight[matchId] = task
    return try await task.value
  }

  private func publish(_ room: Room) {
    rooms[room.matchId] = room
    liveRoomCount.store(rooms.count, ordering: .releasing)
    for userId in [room.seats.p1UserId, room.seats.p2UserId].compactMap(\.self) {
      matchIdByUser[userId] = room.matchId
    }
  }

  private nonisolated func makeRoom(
    matchId: UUID, epoch: Int, state: MatchState, seats: RoomSeats, revealMs: Int, graceMs: Int,
    window: StoredTurnWindow, matchStartedAt: Date? = nil,
    seatChannels: [PlayerSeat: any OutboundChannel] = [:],
    rematchCoordinator: RematchCoordinatorActor<C>? = nil
  ) throws -> Room {
    // Both stores refuse such a match before it gets this far.
    guard let limitMs = state.rules.turnTimeLimitMilliseconds else {
      throw MatchStoreError.invalidRules("an online match needs a positive turn time limit")
    }
    return Room(
      matchId: matchId, roomEpoch: epoch, state: state, seats: seats, revealMs: revealMs,
      graceMs: graceMs, turnTimeLimitMs: limitMs, window: window,
      matchStartedAt: matchStartedAt ?? window.txnNow, store: store, clock: clock,
      lifecycle: RoomLifecycle(
        finished: { [weak self] in await self?.roomFinished($0) },
        evicted: { [weak self] in await self?.evict(matchId: $0, epoch: $1) }),
      logger: logger, seatChannels: seatChannels, rematchCoordinator: rematchCoordinator)
  }

  private static func seats(in bundle: PersistedMatchBundle) -> RoomSeats {
    let first = bundle.players.first { $0.seat == .playerOne }
    let second = bundle.players.first { $0.seat == .playerTwo }
    let series: RematchSeriesState? =
      bundle.seriesState
      ?? bundle.seriesId.map {
        RematchSeriesState(seriesId: $0.uuidString.lowercased(), gameNumber: bundle.seriesGame)
      }
    // A look is only drawn, so a missing one gets a stand-in instead of blocking the match.
    return RoomSeats(
      p1UserId: first?.userId, p2UserId: second?.userId,
      p1Look: first?.look ?? .boarMagnate, p2Look: second?.look ?? .vultureSenator,
      p1Username: first?.username, p2Username: second?.username,
      stageHostSeat: bundle.stageHostSeat,
      p1StageLook: first?.stageLook ?? .standardBroadsheet,
      p2StageLook: second?.stageLook ?? .standardBroadsheet,
      p1ComputerDifficulty: first?.computerDifficulty,
      p2ComputerDifficulty: second?.computerDifficulty,
      series: series,
      p1PartyId: first?.partyId,
      p2PartyId: second?.partyId,
      matchOrigin: bundle.matchOrigin,
      p1ElectionBanner: bundle.p1ElectionBanner,
      p2ElectionBanner: bundle.p2ElectionBanner)
  }

  public func roomFinished(_ matchId: UUID) {
    remove(matchId)
  }

  /// Leaves a newer room for the same match in place.
  public func evict(matchId: UUID, epoch: Int) {
    guard rooms[matchId]?.roomEpoch == epoch else { return }
    remove(matchId)
  }

  private func remove(_ matchId: UUID) {
    rooms[matchId] = nil
    liveRoomCount.store(rooms.count, ordering: .releasing)
    matchIdByUser = matchIdByUser.filter { $0.value != matchId }
  }

  /// A takeover announced on the Postgres channel, by this server or another.
  public func handleRoomNotification(matchId: UUID, epoch: Int, ownerInstance: UUID) async {
    guard let room = rooms[matchId], room.roomEpoch < epoch else { return }
    logger.notice("Match \(matchId) moved to \(ownerInstance) at epoch \(epoch)")
    await room.handleExternalEpochNotice(epoch: epoch)
  }

  /// Catches up on takeovers announced while nobody was listening.
  func reconcile() async {
    for room in Array(rooms.values) {
      do {
        let match = try await store.loadMatch(matchId: room.matchId)
        await handleRoomNotification(
          matchId: match.matchId, epoch: match.roomEpoch, ownerInstance: match.ownerInstance)
      } catch {
        logger.error("Could not check \(room.matchId): \(String(reflecting: error))")
      }
    }
  }

  // MARK: - Players

  public func seat(of userId: UUID) -> (Room, PlayerSeat)? {
    guard let matchId = matchIdByUser[userId], let room = rooms[matchId],
      let seat = room.seats.seat(of: userId)
    else { return nil }
    return (room, seat)
  }

  public func detach(userId: UUID, connectionId: UUID) async {
    guard let (room, seat) = seat(of: userId) else { return }
    await room.detach(seat: seat, connectionId: connectionId)
  }

  /// Seats a connection in the player's running match, or tells it why that failed.
  func reattach(
    userId: UUID, to matchId: UUID, channel: any OutboundChannel, clientSeq: Int?
  ) async {
    do {
      let room = try await roomForReconnect(matchId: matchId)
      guard let seat = room.seats.seat(of: userId) else { throw RoomRegistryError.notAPlayer }
      await room.attach(seat: seat, channel: channel)
    } catch MatchStoreError.matchNotInProgress, MatchStoreError.matchVoided {
      // It ended between the lookup and the takeover, or because of it.
      await channel.send(.error(WireError(code: .notInMatch, clientSeq: clientSeq)))
    } catch {
      if error as? RoomRegistryError != .draining {
        logger.error("Could not reattach to \(matchId): \(String(reflecting: error))")
      }
      await channel.send(.error(WireError(code: .serverBusy, clientSeq: clientSeq)))
      await channel.close(code: .serverDraining)
    }
  }

  // MARK: - Shutdown

  /// Everyone seated in a room here.
  var seatedUsers: Set<UUID> { Set(matchIdByUser.keys) }

  /// Refuses new rooms, then commits and closes every room, including those still being built.
  /// Each room drains on its own, so one slow write does not hold up the others.
  public func drain() async {
    isDraining = true
    await withTaskGroup { group in
      for room in rooms.values { group.addTask { await room.drainForShutdown() } }
      for task in inFlight.values {
        group.addTask {
          if case .success(let room) = await task.result { await room.drainForShutdown() }
        }
      }
    }
  }

  /// Closes every room without waiting for its writes.
  func stopAll() async {
    isDraining = true
    for room in Array(rooms.values) { await room.stop() }
  }
}
