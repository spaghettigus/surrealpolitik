import Foundation
import GameClient
import GameCore
import Observation

/// Top-level tabs inside `LeagueView`.
public nonisolated enum LeagueTab: String, CaseIterable, Equatable, Hashable, Sendable {
  case standings
  case election
  case stats
  case hallOfFame
  case reports

  public var title: String {
    switch self {
    case .standings: "Standings"
    case .election: "Election"
    case .stats: "Stats"
    case .hallOfFame: "Hall"
    case .reports: "Reports"
    }
  }
}

/// Sub-sections inside the Reports tab.
public nonisolated enum LeagueReportSection: String, CaseIterable, Equatable, Hashable, Sendable {
  case matrix
  case loyalty
  case parts

  public var title: String {
    switch self {
    case .matrix: "Matrix"
    case .loyalty: "Loyalty"
    case .parts: "Parts"
    }
  }
}

/// Selected row/column cell inside the 5x5 ideology matchup matrix.
public nonisolated struct MatrixPair: Equatable, Hashable, Sendable {
  public let pick: Ideology
  public let opponent: Ideology

  public init(pick: Ideology, opponent: Ideology) {
    self.pick = pick
    self.opponent = opponent
  }
}

/// Pure matchup relation between two ideology picks for matrix styling.
public nonisolated enum MatchupRelation: Equatable, Hashable, Sendable {
  case tie
  case defeats
  case defeatedBy
  case clash
}

/// Owns League standings, Hall of Fame, and Meta Reports state, loading, and pure display math.
@MainActor
@Observable
public final class LeagueViewModel {
  public private(set) var activeTab: LeagueTab = .standings
  public private(set) var activeReportSection: LeagueReportSection = .matrix
  public private(set) var electionStandings: ClientElectionStandings?
  public private(set) var leaderboard: ClientLeaderboard?
  public private(set) var yourStats: ClientYourStats?
  public private(set) var hallOfFame: ClientHallOfFame?
  public private(set) var metaReports: ClientMetaReports?
  public private(set) var selectedHallSeasonId: String?
  public private(set) var selectedMetaSeasonId: String?
  public private(set) var pendingHallSeasonId: String?
  public private(set) var pendingMetaSeasonId: String?
  public private(set) var failedHallSeasonId: String?
  public private(set) var failedMetaSeasonId: String?
  public private(set) var selectedMatrixPair: MatrixPair?
  public private(set) var selectedPartSlot: CandidatePartSlot = .head
  public private(set) var isLoadingElection: Bool = false
  public private(set) var isLoadingStandings: Bool = false
  public private(set) var isLoadingStats: Bool = false
  public private(set) var isLoadingHall: Bool = false
  public private(set) var isLoadingMeta: Bool = false
  public private(set) var isLoadingProfile: Bool = false
  public private(set) var isLoadingPlayerProfile: Bool = false
  public private(set) var errorMessage: String?
  public private(set) var profileActionError: String?
  public private(set) var profileActionNotice: String?
  public private(set) var inspectedShowcase: CandidateShowcaseProfile?
  public private(set) var inspectedPlayerProfile: ClientPlayerProfile?

  public var isLoading: Bool {
    switch activeTab {
    case .election: isLoadingElection
    case .standings: isLoadingStandings
    case .stats: isLoadingStats
    case .hallOfFame: isLoadingHall
    case .reports: isLoadingMeta
    }
  }

  public var onUnauthorized: (@MainActor () -> Void)?

  private let fetcher: any LeagueDataFetching
  private let nowProvider: @MainActor () -> Date
  private let staleInterval: TimeInterval

  private var electionGeneration: UInt64 = 0
  private var standingsGeneration: UInt64 = 0
  private var statsGeneration: UInt64 = 0
  private var hallGeneration: UInt64 = 0
  private var metaGeneration: UInt64 = 0
  private var profileGeneration: UInt64 = 0

  private var electionTask: Task<Void, Never>?
  private var standingsTask: Task<Void, Never>?
  private var statsTask: Task<Void, Never>?
  private var hallTask: Task<Void, Never>?
  private var metaTask: Task<Void, Never>?
  private var profileTask: Task<Void, Never>?

  private var electionLoadedAt: Date?
  private var standingsLoadedAt: Date?
  private var statsLoadedAt: Date?
  private var hallLoadedAt: Date?
  private var metaLoadedAt: Date?

  public init(
    fetcher: any LeagueDataFetching,
    nowProvider: @escaping @MainActor () -> Date = { Date() },
    staleInterval: TimeInterval = 60
  ) {
    self.fetcher = fetcher
    self.nowProvider = nowProvider
    self.staleInterval = staleInterval
  }

  // MARK: - Computed Display Helpers

  public var activeSeasonLabel: String {
    switch activeTab {
    case .election:
      return electionStandings?.seasonId ?? leaderboard?.seasonId ?? "SEASON"
    case .standings, .stats:
      return leaderboard?.seasonId ?? electionStandings?.seasonId ?? hallOfFame?.seasonId
        ?? metaReports?.seasonId ?? "SEASON"
    case .hallOfFame:
      return hallOfFame?.seasonId ?? selectedHallSeasonId ?? leaderboard?.seasonId ?? "SEASON"
    case .reports:
      return metaReports?.seasonId ?? selectedMetaSeasonId ?? leaderboard?.seasonId ?? "SEASON"
    }
  }

  /// Pure-integer formatting for Electoral College basis points (`10 bps = 1.0 EV`, e.g., `1675 -> "167.5"`).
  public nonisolated static func formatElectoralVotes(bps: Int) -> String {
    let clamped = max(0, bps)
    return "\(clamped / 10).\(clamped % 10)"
  }

  public nonisolated static func cabinetRoleLabel(_ role: ClientCabinetRole) -> String {
    switch role {
    case .president: "President"
    case .vicePresident: "Vice President"
    case .unknown: "Cabinet"
    }
  }

  public var isQualifiedForStandings: Bool {
    guard let standing = leaderboard?.yourStanding else { return false }
    return standing.matchesPlayed >= standing.minimumMatches
  }

  public var isOutsideTopHundred: Bool {
    guard let standing = leaderboard?.yourStanding else { return false }
    return standing.matchesPlayed >= standing.minimumMatches && standing.rank == nil
  }

  public func matchupRelation(pick: Ideology, opponent: Ideology) -> MatchupRelation {
    switch pick.horseshoeMatchup(against: opponent) {
    case .mirror: .tie
    case .defeats: .defeats
    case .losesTo: .defeatedBy
    case .clash: .clash
    }
  }

  public var remainingQualificationMatches: Int {
    guard let standing = leaderboard?.yourStanding else { return 0 }
    return max(0, standing.minimumMatches - standing.matchesPlayed)
  }

  public var selectedMatrixCell: ClientMatchupMatrixCell? {
    guard let pair = selectedMatrixPair else { return nil }
    return matrixCell(pick: pair.pick, opponent: pair.opponent)
  }

  public func matrixCell(pick: Ideology, opponent: Ideology) -> ClientMatchupMatrixCell? {
    metaReports?.matchupMatrix.first { $0.pick == pick && $0.opponent == opponent }
  }

  public func matchWinRatePercent(for cell: ClientMatchupMatrixCell) -> Int {
    guard cell.picks > 0 else { return 0 }
    return Int((Double(cell.matchWins) / Double(cell.picks) * 100.0).rounded())
  }

  public func averagePoints(for cell: ClientMatchupMatrixCell) -> Double {
    guard cell.picks > 0 else { return 0 }
    return Double(cell.halfPoints) / (2.0 * Double(cell.picks))
  }

  public func averagePointsText(for cell: ClientMatchupMatrixCell) -> String {
    let avg = averagePoints(for: cell)
    return String(format: "+%.2f", avg)
  }

  public func matchLosses(for cell: ClientMatchupMatrixCell) -> Int {
    max(0, cell.picks - cell.matchWins - cell.matchDraws)
  }

  public var sortedLoyaltyBuckets: [ClientBaseLoyaltyBucket] {
    guard let buckets = metaReports?.baseLoyalty else { return [] }
    let byDistance = Dictionary(
      buckets.map { ($0.distance, $0) },
      uniquingKeysWith: { _, latest in latest }
    )
    return [0, 1, 2].map { distance in
      byDistance[distance]
        ?? ClientBaseLoyaltyBucket(
          distance: distance,
          picks: 0,
          turnWins: 0,
          ties: 0,
          halfPoints: 0,
          matchWins: 0
        )
    }
  }

  public var totalLoyaltyPicks: Int {
    sortedLoyaltyBuckets.reduce(0) { $0 + $1.picks }
  }

  public func loyaltySharePercent(for bucket: ClientBaseLoyaltyBucket) -> Int {
    let total = totalLoyaltyPicks
    guard total > 0 else { return 0 }
    return Int((Double(bucket.picks) / Double(total) * 100.0).rounded())
  }

  public func loyaltyWinRatePercent(for bucket: ClientBaseLoyaltyBucket) -> Int {
    guard bucket.picks > 0 else { return 0 }
    return Int((Double(bucket.matchWins) / Double(bucket.picks) * 100.0).rounded())
  }

  public func loyaltyAveragePointsText(for bucket: ClientBaseLoyaltyBucket) -> String {
    guard bucket.picks > 0 else { return "+0.00" }
    let avg = Double(bucket.halfPoints) / (2.0 * Double(bucket.picks))
    return String(format: "+%.2f", avg)
  }

  /// Normalizes the server's 17 pick-speed buckets (`-1` Early through `15` = 15s+).
  public var normalizedPickSpeedBuckets: [ClientPickSpeedBucket] {
    let raw = metaReports?.pickSpeed ?? []
    let counts = Dictionary(
      raw.map { ($0.secondBucket, $0.picks) },
      uniquingKeysWith: { _, latest in latest }
    )
    return (-1...15).map { bucket in
      ClientPickSpeedBucket(secondBucket: bucket, picks: counts[bucket] ?? 0)
    }
  }

  public var pickSpeedMaxCount: Int {
    normalizedPickSpeedBuckets.map(\.picks).max() ?? 0
  }

  public var pickSpeedPeakBucket: ClientPickSpeedBucket? {
    normalizedPickSpeedBuckets.filter { $0.picks > 0 }.max { lhs, rhs in
      if lhs.picks != rhs.picks {
        return lhs.picks < rhs.picks
      }
      return lhs.secondBucket > rhs.secondBucket
    }
  }

  public var pickSpeedMedianBucket: Int? {
    let buckets = normalizedPickSpeedBuckets
    let total = buckets.reduce(0) { $0 + $1.picks }
    guard total > 0 else { return nil }
    let target = (total + 1) / 2
    var running = 0
    for bucket in buckets {
      running += bucket.picks
      if running >= target {
        return bucket.secondBucket
      }
    }
    return buckets.last?.secondBucket
  }

  public var filteredPopularParts: [ClientPopularPartCount] {
    guard let parts = metaReports?.popularParts else { return [] }
    return
      parts
      .filter { $0.slot == selectedPartSlot.rawValue }
      .sorted { lhs, rhs in
        if lhs.players != rhs.players {
          return lhs.players > rhs.players
        }
        if lhs.matches != rhs.matches {
          return lhs.matches > rhs.matches
        }
        return lhs.value < rhs.value
      }
  }

  public func partSharePercent(for part: ClientPopularPartCount) -> Int {
    let distinct = metaReports?.distinctPlayers ?? 0
    guard distinct > 0 else { return 0 }
    return min(100, Int((Double(part.players) / Double(distinct) * 100.0).rounded()))
  }

  // MARK: - Formatting Helpers

  public nonisolated static func formatElo(_ value: Int) -> String {
    value.formatted(.number)
  }

  public nonisolated static func pickSpeedBucketLabel(_ bucket: Int) -> String {
    switch bucket {
    case ..<0: "Early"
    case 0: "<1s"
    case 15...: "15s+"
    default: "\(bucket)s"
    }
  }

  public nonisolated static func loyaltyTitle(for distance: Int) -> String {
    let halfPoints = Scoring.halfPointsForWin(distance: distance)
    let multiplier = HalfPointFormatter.formatMultiplier(halfPoints: halfPoints)
    switch distance {
    case 0: return "Own Stance (\(multiplier))"
    case 1: return "Neighbor (\(multiplier))"
    default: return "Opposite (\(multiplier))"
    }
  }

  public nonisolated static func badgeTitle(_ tier: ClientBadgeTier) -> String {
    switch tier {
    case .seasonChampion: "Season Champion"
    case .seasonPodium: "Season Podium"
    case .seasonTopTen: "Season Top 10"
    case .unknown: "Season Honoree"
    }
  }

  public nonisolated static func standingTierLabel(for rank: Int) -> String {
    switch rank {
    case 1: "Champion"
    case 2...3: "Podium"
    case 4...10: "Top 10"
    default: "Ranked"
    }
  }

  public nonisolated static func slotDisplayName(_ slot: CandidatePartSlot) -> String {
    slot.displayName
  }

  public nonisolated static func emoteSlotDisplayName(_ slot: CandidateEmoteSlot) -> String {
    switch slot {
    case .celebration: "Celebrate"
    case .reaction: "React"
    case .dance: "Dance"
    }
  }

  public nonisolated static func partDisplayName(_ value: String) -> String {
    value
      .replacingOccurrences(of: "_", with: " ")
      .capitalized
  }

  public nonisolated static func utcResetDateLabel(_ date: Date) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
    let formatter = DateFormatter()
    formatter.calendar = calendar
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "MMM d"
    return "RESETS \(formatter.string(from: date).uppercased()) UTC"
  }

  // MARK: - Intents

  /// Marks loaded standings and reports stale so the next League open automatically refetches.
  public func invalidateAfterMatch() {
    electionLoadedAt = nil
    standingsLoadedAt = nil
    statsLoadedAt = nil
    hallLoadedAt = nil
    metaLoadedAt = nil
  }

  public func loadInitialIfNeeded() async {
    switch activeTab {
    case .election:
      if electionStandings == nil || isStale(electionLoadedAt) {
        await loadElectionStandings()
      }
    case .standings:
      if leaderboard == nil || isStale(standingsLoadedAt) {
        await loadLeaderboard()
      }
    case .stats:
      if yourStats == nil || isStale(statsLoadedAt) {
        await loadYourStats()
      }
    case .hallOfFame:
      if hallOfFame == nil || isStale(hallLoadedAt) {
        await loadHallOfFame(seasonId: selectedHallSeasonId)
      }
    case .reports:
      if metaReports == nil || isStale(metaLoadedAt) {
        await loadMetaReports(seasonId: selectedMetaSeasonId)
      }
    }
  }

  public func selectTabAndLoad(_ tab: LeagueTab) async {
    cancelPendingProfileLoad()
    activeTab = tab
    errorMessage = nil
    switch tab {
    case .election:
      if electionStandings == nil || isStale(electionLoadedAt) {
        await loadElectionStandings()
      }
    case .standings:
      if leaderboard == nil || isStale(standingsLoadedAt) {
        await loadLeaderboard()
      }
    case .stats:
      if yourStats == nil || isStale(statsLoadedAt) {
        await loadYourStats()
      }
    case .hallOfFame:
      if hallOfFame == nil || isStale(hallLoadedAt) {
        await loadHallOfFame(seasonId: selectedHallSeasonId)
      }
    case .reports:
      if metaReports == nil || isStale(metaLoadedAt) {
        await loadMetaReports(seasonId: selectedMetaSeasonId)
      }
    }
  }

  /// Sets the preferred League tab without starting a network load (safe while signed out before
  /// the Sign in with Apple modal completes).
  public func prepareInitialTab(_ tab: LeagueTab) {
    activeTab = tab
  }

  public func selectTab(_ tab: LeagueTab) {
    cancelPendingProfileLoad()
    activeTab = tab
    errorMessage = nil
    switch tab {
    case .election:
      guard electionStandings == nil || isStale(electionLoadedAt) else { return }
      electionTask?.cancel()
      electionTask = Task { [weak self] in
        await self?.loadElectionStandings()
      }
    case .standings:
      guard leaderboard == nil || isStale(standingsLoadedAt) else { return }
      standingsTask?.cancel()
      standingsTask = Task { [weak self] in
        await self?.loadLeaderboard()
      }
    case .stats:
      guard yourStats == nil || isStale(statsLoadedAt) else { return }
      statsTask?.cancel()
      statsTask = Task { [weak self] in
        await self?.loadYourStats()
      }
    case .hallOfFame:
      guard hallOfFame == nil || isStale(hallLoadedAt) else { return }
      let targetSeason = selectedHallSeasonId
      hallTask?.cancel()
      hallTask = Task { [weak self] in
        await self?.loadHallOfFame(seasonId: targetSeason)
      }
    case .reports:
      guard metaReports == nil || isStale(metaLoadedAt) else { return }
      let targetSeason = selectedMetaSeasonId
      metaTask?.cancel()
      metaTask = Task { [weak self] in
        await self?.loadMetaReports(seasonId: targetSeason)
      }
    }
  }

  public func selectReportSection(_ section: LeagueReportSection) {
    activeReportSection = section
  }

  public func selectHallSeasonAndLoad(_ seasonId: String) async {
    guard
      selectedHallSeasonId != seasonId || hallOfFame?.seasonId != seasonId
        || failedHallSeasonId == seasonId
    else { return }
    errorMessage = nil
    await loadHallOfFame(seasonId: seasonId)
  }

  public func selectHallSeason(_ seasonId: String) {
    guard
      selectedHallSeasonId != seasonId || hallOfFame?.seasonId != seasonId
        || failedHallSeasonId == seasonId
    else { return }
    errorMessage = nil
    hallTask?.cancel()
    hallTask = Task { [weak self] in
      await self?.loadHallOfFame(seasonId: seasonId)
    }
  }

  public func selectMetaSeasonAndLoad(_ seasonId: String) async {
    guard
      selectedMetaSeasonId != seasonId || metaReports?.seasonId != seasonId
        || failedMetaSeasonId == seasonId
    else { return }
    errorMessage = nil
    await loadMetaReports(seasonId: seasonId)
  }

  public func selectMetaSeason(_ seasonId: String) {
    guard
      selectedMetaSeasonId != seasonId || metaReports?.seasonId != seasonId
        || failedMetaSeasonId == seasonId
    else { return }
    errorMessage = nil
    metaTask?.cancel()
    metaTask = Task { [weak self] in
      await self?.loadMetaReports(seasonId: seasonId)
    }
  }

  public func selectMatrixCell(pick: Ideology, opponent: Ideology) {
    selectedMatrixPair = MatrixPair(pick: pick, opponent: opponent)
  }

  public func selectPartSlot(_ slot: CandidatePartSlot) {
    selectedPartSlot = slot
  }

  public func refreshActiveTab() async {
    errorMessage = nil
    switch activeTab {
    case .election:
      await loadElectionStandings()
    case .standings:
      await loadLeaderboard()
    case .stats:
      await loadYourStats()
    case .hallOfFame:
      await loadHallOfFame(seasonId: selectedHallSeasonId)
    case .reports:
      await loadMetaReports(seasonId: selectedMetaSeasonId)
    }
  }

  public func retryActiveTab() async {
    errorMessage = nil
    switch activeTab {
    case .election:
      await loadElectionStandings()
    case .standings:
      await loadLeaderboard()
    case .stats:
      await loadYourStats()
    case .hallOfFame:
      await loadHallOfFame(seasonId: failedHallSeasonId ?? selectedHallSeasonId)
    case .reports:
      await loadMetaReports(seasonId: failedMetaSeasonId ?? selectedMetaSeasonId)
    }
  }

  public func dismissError() {
    errorMessage = nil
  }

  public func resetOnSignOut() {
    electionTask?.cancel()
    electionTask = nil
    standingsTask?.cancel()
    standingsTask = nil
    statsTask?.cancel()
    statsTask = nil
    hallTask?.cancel()
    hallTask = nil
    metaTask?.cancel()
    metaTask = nil
    profileTask?.cancel()
    profileTask = nil

    electionGeneration &+= 1
    standingsGeneration &+= 1
    statsGeneration &+= 1
    hallGeneration &+= 1
    metaGeneration &+= 1
    profileGeneration &+= 1

    activeTab = .standings
    activeReportSection = .matrix
    electionStandings = nil
    leaderboard = nil
    yourStats = nil
    hallOfFame = nil
    metaReports = nil
    selectedHallSeasonId = nil
    selectedMetaSeasonId = nil
    pendingHallSeasonId = nil
    pendingMetaSeasonId = nil
    failedHallSeasonId = nil
    failedMetaSeasonId = nil
    selectedMatrixPair = nil
    selectedPartSlot = .head
    isLoadingElection = false
    isLoadingStandings = false
    isLoadingStats = false
    isLoadingHall = false
    isLoadingMeta = false
    isLoadingProfile = false
    isLoadingPlayerProfile = false
    electionLoadedAt = nil
    standingsLoadedAt = nil
    statsLoadedAt = nil
    hallLoadedAt = nil
    metaLoadedAt = nil
    errorMessage = nil
    profileActionError = nil
    profileActionNotice = nil
    inspectedShowcase = nil
    inspectedPlayerProfile = nil
  }

  public func inspectCabinetLeader(_ leader: ClientCabinetLeader, partyId: String, seasonId: String)
  {
    guard leader.username != "Former Candidate" else { return }
    let partyName = PoliticalPartyCatalog.party(id: partyId)?.shortName ?? partyId
    let roleName = Self.cabinetRoleLabel(leader.role)
    let fallback = CandidateShowcaseProfile(
      id: "cabinet.\(seasonId).\(partyId).\(leader.role).\(leader.username)",
      displayName: leader.username,
      subtitle: "\(roleName) · \(partyName) · \(seasonId)",
      rank: leader.role == .president ? 1 : 2,
      seasonElo: leader.seasonalElo > 0 ? leader.seasonalElo : nil,
      peakElo: nil,
      matchesPlayed: leader.publicGEMatches > 0 ? leader.publicGEMatches : nil,
      look: leader.look ?? .boarMagnate,
      stageLook: leader.stageLook ?? .standardBroadsheet,
      badge: leader.role == .president ? .seasonChampion : .seasonPodium
    )
    if let userId = leader.userId {
      openPlayerProfile(
        userId: userId,
        fallbackShowcase: (leader.look != nil || leader.stageLook != nil) ? fallback : nil
      )
      return
    }
    inspectedShowcase = fallback
  }

  // MARK: - Candidate Stage Showcases & Rival Profiles (Standings, Hall of Fame & Stats)

  public func inspectStanding(_ entry: ClientSeasonStandingEntry, seasonId: String) {
    let fallback = CandidateShowcaseProfile(
      id: "standing.\(seasonId).\(entry.rank).\(entry.username)",
      displayName: entry.username,
      subtitle: "Rank #\(entry.rank) · \(seasonId)",
      rank: entry.rank,
      seasonElo: entry.currentSeasonElo,
      peakElo: entry.lifetimeBestElo,
      matchesPlayed: entry.matchesPlayed,
      look: entry.look ?? .boarMagnate,
      stageLook: entry.stageLook ?? .standardBroadsheet,
      badge: entry.rank == 1
        ? .seasonChampion
        : (entry.rank <= 3 ? .seasonPodium : (entry.rank <= 10 ? .seasonTopTen : nil))
    )
    if let userId = entry.userId {
      openPlayerProfile(
        userId: userId,
        fallbackShowcase: (entry.look != nil || entry.stageLook != nil) ? fallback : nil
      )
      return
    }
    inspectedShowcase = fallback
  }

  public func inspectYourStanding(
    _ standing: ClientYourStanding,
    seasonId: String,
    look: CandidateLook,
    stageLook: StageLook
  ) {
    let rankText = standing.rank.map { "Rank #\($0) · \(seasonId)" } ?? "Unranked · \(seasonId)"
    inspectedShowcase = CandidateShowcaseProfile(
      id: "your-standing.\(seasonId)",
      displayName: standing.username ?? "Your Candidate",
      subtitle: rankText,
      rank: standing.rank,
      seasonElo: standing.currentSeasonElo,
      peakElo: standing.lifetimeBestElo,
      matchesPlayed: standing.matchesPlayed,
      look: look,
      stageLook: stageLook,
      badge: standing.rank.flatMap { r in
        r == 1 ? .seasonChampion : (r <= 3 ? .seasonPodium : (r <= 10 ? .seasonTopTen : nil))
      }
    )
  }

  public func inspectHallEntry(_ entry: ClientHallOfFameEntry, seasonId: String) {
    guard !entry.isFormerCandidate else { return }
    let subtitle =
      entry.badge.map { "\(seasonId) · \(Self.badgeTitle($0))" }
      ?? "\(seasonId) · Hall of Fame #\(entry.rank)"
    let fallback = CandidateShowcaseProfile(
      id: "hall.\(seasonId).\(entry.rank)",
      displayName: entry.displayName,
      subtitle: subtitle,
      rank: entry.rank,
      seasonElo: entry.finalElo,
      peakElo: nil,
      matchesPlayed: nil,
      look: entry.look ?? .boarMagnate,
      stageLook: entry.stageLook ?? .standardBroadsheet,
      badge: entry.badge
    )
    if let userId = entry.userId {
      openPlayerProfile(
        userId: userId,
        fallbackShowcase: (entry.look != nil || entry.stageLook != nil) ? fallback : nil
      )
      return
    }
    inspectedShowcase = fallback
  }

  public func openPlayerProfile(
    userId: UUID,
    fallbackShowcase: CandidateShowcaseProfile? = nil
  ) {
    errorMessage = nil
    profileActionError = nil
    profileActionNotice = nil
    profileTask?.cancel()
    profileTask = Task { [weak self] in
      await self?.loadPlayerProfile(userId: userId, fallbackShowcase: fallbackShowcase)
    }
  }

  public func dismissPlayerProfile() {
    profileTask?.cancel()
    profileTask = nil
    profileGeneration &+= 1
    isLoadingProfile = false
    isLoadingPlayerProfile = false
    profileActionError = nil
    profileActionNotice = nil
    inspectedPlayerProfile = nil
  }

  public func toggleBlockInspectedPlayer() async {
    guard let profile = inspectedPlayerProfile else { return }
    let generation = profileGeneration
    isLoadingProfile = true
    profileActionError = nil
    profileActionNotice = nil
    defer {
      if generation == profileGeneration {
        isLoadingProfile = false
      }
    }
    do {
      if profile.isBlocked {
        try await fetcher.unblockPlayer(userId: profile.userId)
      } else {
        try await fetcher.blockPlayer(userId: profile.userId)
      }
      guard generation == profileGeneration,
        let current = inspectedPlayerProfile,
        current.userId == profile.userId
      else { return }
      inspectedPlayerProfile = ClientPlayerProfile(
        userId: current.userId,
        username: current.username,
        currentSeasonElo: current.currentSeasonElo,
        lifetimeBestElo: current.lifetimeBestElo,
        look: current.look,
        stageLook: current.stageLook,
        badges: current.badges,
        reportCard: current.reportCard,
        isBlocked: !profile.isBlocked
      )
      profileActionNotice = profile.isBlocked ? "Candidate unblocked." : "Candidate blocked."
    } catch {
      guard generation == profileGeneration else { return }
      if case .server(let statusCode, let code, _, _) = error,
        statusCode == 401 || code == .unauthorized || code == .invalidToken
      {
        handleFetchError(error)
      } else if case .missingSessionToken = error {
        handleFetchError(error)
      } else {
        profileActionError = describe(error)
      }
    }
  }

  private func cancelPendingProfileLoad() {
    profileTask?.cancel()
    profileTask = nil
    profileGeneration &+= 1
    isLoadingPlayerProfile = false
    isLoadingProfile = false
  }

  public func dismissShowcase() {
    inspectedShowcase = nil
  }

  // MARK: - Debug Visual Staging

  #if DEBUG
    public func applyDebugVisualStage(_ stage: String) {
      electionTask?.cancel()
      electionTask = nil
      standingsTask?.cancel()
      standingsTask = nil
      hallTask?.cancel()
      hallTask = nil
      metaTask?.cancel()
      metaTask = nil

      electionGeneration &+= 1
      standingsGeneration &+= 1
      hallGeneration &+= 1
      metaGeneration &+= 1
      isLoadingElection = false
      isLoadingStandings = false
      isLoadingHall = false
      isLoadingMeta = false
      errorMessage = nil

      let now = nowProvider()

      switch stage {
      case "league-election":
        activeTab = .election
        electionStandings = DebugLeagueFixtures.electionStandings
        electionLoadedAt = now
        inspectedShowcase = nil
        inspectedPlayerProfile = nil
      case "party-hq":
        activeTab = .election
        electionStandings = DebugLeagueFixtures.electionStandings(
          forYourPartyId: PoliticalPartyCatalog.taurineThicknecksID)
        electionLoadedAt = now
        inspectedShowcase = nil
        inspectedPlayerProfile = nil
      case "party-hq-trailing":
        activeTab = .election
        electionStandings = DebugLeagueFixtures.electionStandings(
          forYourPartyId: PoliticalPartyCatalog.cryptoKeepersID)
        electionLoadedAt = now
        inspectedShowcase = nil
        inspectedPlayerProfile = nil
      case "party-hq-opera":
        activeTab = .election
        electionStandings = DebugLeagueFixtures.electionStandings(
          forYourPartyId: PoliticalPartyCatalog.witchesAndStitchesID)
        electionLoadedAt = now
        inspectedShowcase = nil
        inspectedPlayerProfile = nil
      case "league-standings":
        activeTab = .standings
        leaderboard = DebugLeagueFixtures.standingsQualified
        standingsLoadedAt = now
        inspectedShowcase = nil
      case "league-showcase":
        activeTab = .standings
        leaderboard = DebugLeagueFixtures.standingsQualified
        standingsLoadedAt = now
        if let top = DebugLeagueFixtures.standingsQualified.entries.first {
          inspectStanding(top, seasonId: DebugLeagueFixtures.standingsQualified.seasonId)
        }
      case "league-unranked":
        activeTab = .standings
        leaderboard = DebugLeagueFixtures.standingsUnranked
        standingsLoadedAt = now
      case "league-hall":
        activeTab = .hallOfFame
        hallOfFame = DebugLeagueFixtures.hallOfFameFinal
        selectedHallSeasonId = DebugLeagueFixtures.hallOfFameFinal.seasonId
        hallLoadedAt = now
      case "league-hall-closing":
        activeTab = .hallOfFame
        hallOfFame = DebugLeagueFixtures.hallOfFameClosing
        selectedHallSeasonId = DebugLeagueFixtures.hallOfFameClosing.seasonId
        hallLoadedAt = now
      case "league-matrix":
        activeTab = .reports
        activeReportSection = .matrix
        metaReports = DebugLeagueFixtures.metaReportsAvailable
        selectedMetaSeasonId = DebugLeagueFixtures.metaReportsAvailable.seasonId
        selectedMatrixPair = MatrixPair(pick: .radical, opponent: .liberal)
        metaLoadedAt = now
      case "league-loyalty":
        activeTab = .reports
        activeReportSection = .loyalty
        metaReports = DebugLeagueFixtures.metaReportsAvailable
        selectedMetaSeasonId = DebugLeagueFixtures.metaReportsAvailable.seasonId
        metaLoadedAt = now
      case "league-parts":
        activeTab = .reports
        activeReportSection = .parts
        metaReports = DebugLeagueFixtures.metaReportsAvailable
        selectedMetaSeasonId = DebugLeagueFixtures.metaReportsAvailable.seasonId
        selectedPartSlot = .head
        metaLoadedAt = now
      case "league-privacy-gate":
        activeTab = .reports
        activeReportSection = .matrix
        metaReports = DebugLeagueFixtures.metaReportsPrivacyGate
        selectedMetaSeasonId = DebugLeagueFixtures.metaReportsPrivacyGate.seasonId
        metaLoadedAt = now
      case "league-stats":
        activeTab = .stats
        leaderboard = DebugLeagueFixtures.standingsQualified
        yourStats = DebugLeagueFixtures.yourStats
        statsLoadedAt = now
        inspectedShowcase = nil
        inspectedPlayerProfile = nil
      case "league-player-profile":
        activeTab = .standings
        leaderboard = DebugLeagueFixtures.standingsQualified
        standingsLoadedAt = now
        inspectedShowcase = nil
        inspectedPlayerProfile = DebugLeagueFixtures.samplePlayerProfile
      default:
        break
      }
    }
  #endif

  // MARK: - Loaders

  private func isStale(_ loadedAt: Date?) -> Bool {
    guard let loadedAt else { return true }
    return nowProvider().timeIntervalSince(loadedAt) >= staleInterval
  }

  private func loadElectionStandings() async {
    guard !Task.isCancelled else { return }
    electionGeneration &+= 1
    let generation = electionGeneration
    isLoadingElection = true
    errorMessage = nil
    defer {
      if generation == electionGeneration {
        isLoadingElection = false
      }
    }

    do {
      let fetched = try await fetcher.fetchElectionStandings(seasonId: nil)
      guard !Task.isCancelled, generation == electionGeneration else { return }
      electionStandings = fetched
      electionLoadedAt = nowProvider()
    } catch {
      guard !Task.isCancelled, generation == electionGeneration else { return }
      handleFetchError(error)
    }
  }

  private func loadLeaderboard() async {
    guard !Task.isCancelled else { return }
    standingsGeneration &+= 1
    let generation = standingsGeneration
    isLoadingStandings = true
    errorMessage = nil
    defer {
      if generation == standingsGeneration {
        isLoadingStandings = false
      }
    }

    do {
      let fetched = try await fetcher.fetchLeaderboard()
      guard !Task.isCancelled, generation == standingsGeneration else { return }
      leaderboard = fetched
      standingsLoadedAt = nowProvider()
    } catch {
      guard !Task.isCancelled, generation == standingsGeneration else { return }
      handleFetchError(error)
    }
  }

  private func loadYourStats() async {
    guard !Task.isCancelled else { return }
    statsGeneration &+= 1
    let generation = statsGeneration
    isLoadingStats = true
    errorMessage = nil
    defer {
      if generation == statsGeneration {
        isLoadingStats = false
      }
    }

    do {
      let fetched = try await fetcher.fetchYourStats()
      guard !Task.isCancelled, generation == statsGeneration else { return }
      yourStats = fetched
      statsLoadedAt = nowProvider()
    } catch {
      guard !Task.isCancelled, generation == statsGeneration else { return }
      handleFetchError(error)
    }
  }

  private func loadPlayerProfile(
    userId: UUID,
    fallbackShowcase: CandidateShowcaseProfile? = nil
  ) async {
    guard !Task.isCancelled else { return }
    profileGeneration &+= 1
    let generation = profileGeneration
    isLoadingProfile = true
    isLoadingPlayerProfile = true
    errorMessage = nil
    profileActionError = nil
    profileActionNotice = nil
    defer {
      if generation == profileGeneration {
        isLoadingProfile = false
        isLoadingPlayerProfile = false
      }
    }

    do {
      let fetched = try await fetcher.fetchPlayerProfile(userId: userId)
      guard !Task.isCancelled, generation == profileGeneration else { return }
      inspectedPlayerProfile = fetched
    } catch {
      guard !Task.isCancelled, generation == profileGeneration else { return }
      handleFetchError(error)
      let isAuthError: Bool =
        if case .server(let statusCode, let code, _, _) = error {
          statusCode == 401 || code == .unauthorized || code == .invalidToken
        } else if case .missingSessionToken = error {
          true
        } else {
          false
        }
      if !isAuthError, let fallbackShowcase {
        inspectedShowcase = fallbackShowcase
      }
    }
  }

  private func loadHallOfFame(seasonId: String?) async {
    guard !Task.isCancelled else { return }
    hallGeneration &+= 1
    let generation = hallGeneration
    isLoadingHall = true
    pendingHallSeasonId = seasonId
    failedHallSeasonId = nil
    errorMessage = nil
    defer {
      if generation == hallGeneration {
        isLoadingHall = false
        pendingHallSeasonId = nil
      }
    }

    do {
      let fetched = try await fetcher.fetchHallOfFame(seasonId: seasonId)
      guard !Task.isCancelled, generation == hallGeneration else { return }
      hallOfFame = fetched
      selectedHallSeasonId = fetched.seasonId
      failedHallSeasonId = nil
      hallLoadedAt = nowProvider()
    } catch {
      guard !Task.isCancelled, generation == hallGeneration else { return }
      failedHallSeasonId = seasonId
      handleFetchError(error)
    }
  }

  private func loadMetaReports(seasonId: String?) async {
    guard !Task.isCancelled else { return }
    metaGeneration &+= 1
    let generation = metaGeneration
    isLoadingMeta = true
    pendingMetaSeasonId = seasonId
    failedMetaSeasonId = nil
    errorMessage = nil
    defer {
      if generation == metaGeneration {
        isLoadingMeta = false
        pendingMetaSeasonId = nil
      }
    }

    do {
      let fetched = try await fetcher.fetchMetaReports(seasonId: seasonId)
      guard !Task.isCancelled, generation == metaGeneration else { return }
      metaReports = fetched
      selectedMetaSeasonId = fetched.seasonId
      failedMetaSeasonId = nil
      metaLoadedAt = nowProvider()
      if selectedMatrixPair == nil && fetched.isAvailable {
        selectedMatrixPair = MatrixPair(pick: .radical, opponent: .liberal)
      }
    } catch {
      guard !Task.isCancelled, generation == metaGeneration else { return }
      failedMetaSeasonId = seasonId
      handleFetchError(error)
    }
  }

  private func handleFetchError(_ error: ClientHTTPError) {
    if case .server(let statusCode, let code, _, _) = error,
      statusCode == 401 || code == .unauthorized || code == .invalidToken
    {
      errorMessage = "Your session expired. Sign in again to view the League."
      onUnauthorized?()
      return
    }
    if case .missingSessionToken = error {
      errorMessage = "Sign in with Apple to view the League."
      onUnauthorized?()
      return
    }
    errorMessage = describe(error)
  }

  private func describe(_ error: ClientHTTPError) -> String {
    switch error {
    case .server(_, let code, _, let message):
      switch code {
      case .invalidSeasonId, .seasonNotFound:
        return "That season archive is not available yet."
      case .unauthorized, .invalidToken:
        return "Your session expired. Sign in again to view the League."
      default:
        return message ?? "Could not load League data. Try again."
      }
    case .missingSessionToken:
      return "Sign in with Apple to view the League."
    case .transportFailed:
      return "Could not reach the League server. Check your connection."
    case .tokenStorageFailed:
      return "Could not read your saved session on this device."
    case .invalidResponse, .decodingFailed, .unexpectedStatus:
      return "The League server returned an unexpected response."
    }
  }
}
