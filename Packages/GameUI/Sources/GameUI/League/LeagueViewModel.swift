import Foundation
import GameClient
import GameCore
import Observation

/// Top-level tabs inside `LeagueView`.
public nonisolated enum LeagueTab: String, CaseIterable, Equatable, Hashable, Sendable {
  case standings
  case hallOfFame
  case reports

  public var title: String {
    switch self {
    case .standings: "Standings"
    case .hallOfFame: "Hall of Fame"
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

/// Owns League standings, Hall of Fame, and Meta Reports state, loading, and pure display math.
@MainActor
@Observable
public final class LeagueViewModel {
  public private(set) var activeTab: LeagueTab = .standings
  public private(set) var activeReportSection: LeagueReportSection = .matrix
  public private(set) var leaderboard: ClientLeaderboard?
  public private(set) var hallOfFame: ClientHallOfFame?
  public private(set) var metaReports: ClientMetaReports?
  public private(set) var selectedHallSeasonId: String?
  public private(set) var selectedMetaSeasonId: String?
  public private(set) var selectedMatrixPair: MatrixPair?
  public private(set) var selectedPartSlot: CandidatePartSlot = .face
  public private(set) var isLoading: Bool = false
  public private(set) var errorMessage: String?

  public var onUnauthorized: (@MainActor () -> Void)?

  private let fetcher: any LeagueDataFetching
  private var loadGeneration: UInt64 = 0

  public init(fetcher: any LeagueDataFetching) {
    self.fetcher = fetcher
  }

  // MARK: - Computed Display Helpers

  public var activeSeasonLabel: String {
    switch activeTab {
    case .standings:
      return leaderboard?.seasonId ?? hallOfFame?.seasonId ?? metaReports?.seasonId ?? "SEASON"
    case .hallOfFame:
      return hallOfFame?.seasonId ?? selectedHallSeasonId ?? leaderboard?.seasonId ?? "SEASON"
    case .reports:
      return metaReports?.seasonId ?? selectedMetaSeasonId ?? leaderboard?.seasonId ?? "SEASON"
    }
  }

  public var isQualifiedForStandings: Bool {
    guard let standing = leaderboard?.yourStanding else { return false }
    return standing.rank != nil && standing.matchesPlayed >= standing.minimumMatches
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
    let byDistance = Dictionary(uniqueKeysWithValues: buckets.map { ($0.distance, $0) })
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
    let counts = Dictionary(uniqueKeysWithValues: raw.map { ($0.secondBucket, $0.picks) })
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

  public nonisolated static func pickSpeedBucketLabel(_ bucket: Int) -> String {
    switch bucket {
    case ..<0: "Early"
    case 0: "<1s"
    case 15...: "15s+"
    default: "\(bucket)s"
    }
  }

  public nonisolated static func loyaltyTitle(for distance: Int) -> String {
    switch distance {
    case 0: "Own Stance (2x)"
    case 1: "Neighbor (1x)"
    default: "Opposite (0.5x)"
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
    switch slot {
    case .face: "Face"
    case .eyes: "Eyes"
    case .ears: "Ears"
    case .mouth: "Mouth"
    case .arms: "Arms"
    case .legs: "Legs"
    case .outfit: "Outfit"
    case .accessory: "Accessory"
    case .accessoryColor: "Color"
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

  public func loadInitialIfNeeded() async {
    switch activeTab {
    case .standings:
      if leaderboard == nil {
        await loadLeaderboard()
      }
    case .hallOfFame:
      if hallOfFame == nil {
        await loadHallOfFame(seasonId: selectedHallSeasonId)
      }
    case .reports:
      if metaReports == nil {
        await loadMetaReports(seasonId: selectedMetaSeasonId)
      }
    }
  }

  public func selectTab(_ tab: LeagueTab) {
    activeTab = tab
    errorMessage = nil
    Task { [weak self] in
      await self?.loadInitialIfNeeded()
    }
  }

  public func selectReportSection(_ section: LeagueReportSection) {
    activeReportSection = section
  }

  public func selectHallSeason(_ seasonId: String) {
    guard selectedHallSeasonId != seasonId || hallOfFame?.seasonId != seasonId else { return }
    selectedHallSeasonId = seasonId
    errorMessage = nil
    Task { [weak self] in
      await self?.loadHallOfFame(seasonId: seasonId)
    }
  }

  public func selectMetaSeason(_ seasonId: String) {
    guard selectedMetaSeasonId != seasonId || metaReports?.seasonId != seasonId else { return }
    selectedMetaSeasonId = seasonId
    errorMessage = nil
    Task { [weak self] in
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
    case .standings:
      await loadLeaderboard()
    case .hallOfFame:
      await loadHallOfFame(seasonId: selectedHallSeasonId)
    case .reports:
      await loadMetaReports(seasonId: selectedMetaSeasonId)
    }
  }

  public func dismissError() {
    errorMessage = nil
  }

  public func resetOnSignOut() {
    loadGeneration &+= 1
    activeTab = .standings
    activeReportSection = .matrix
    leaderboard = nil
    hallOfFame = nil
    metaReports = nil
    selectedHallSeasonId = nil
    selectedMetaSeasonId = nil
    selectedMatrixPair = nil
    selectedPartSlot = .face
    isLoading = false
    errorMessage = nil
  }

  // MARK: - Debug Visual Staging

  #if DEBUG
    public func applyDebugVisualStage(_ stage: String) {
      loadGeneration &+= 1
      isLoading = false
      errorMessage = nil

      switch stage {
      case "league-standings":
        activeTab = .standings
        leaderboard = DebugLeagueFixtures.standingsQualified
      case "league-unranked":
        activeTab = .standings
        leaderboard = DebugLeagueFixtures.standingsUnranked
      case "league-hall":
        activeTab = .hallOfFame
        hallOfFame = DebugLeagueFixtures.hallOfFameFinal
        selectedHallSeasonId = DebugLeagueFixtures.hallOfFameFinal.seasonId
      case "league-hall-closing":
        activeTab = .hallOfFame
        hallOfFame = DebugLeagueFixtures.hallOfFameClosing
        selectedHallSeasonId = DebugLeagueFixtures.hallOfFameClosing.seasonId
      case "league-matrix":
        activeTab = .reports
        activeReportSection = .matrix
        metaReports = DebugLeagueFixtures.metaReportsAvailable
        selectedMetaSeasonId = DebugLeagueFixtures.metaReportsAvailable.seasonId
        selectedMatrixPair = MatrixPair(pick: .radical, opponent: .liberal)
      case "league-loyalty":
        activeTab = .reports
        activeReportSection = .loyalty
        metaReports = DebugLeagueFixtures.metaReportsAvailable
        selectedMetaSeasonId = DebugLeagueFixtures.metaReportsAvailable.seasonId
      case "league-parts":
        activeTab = .reports
        activeReportSection = .parts
        metaReports = DebugLeagueFixtures.metaReportsAvailable
        selectedMetaSeasonId = DebugLeagueFixtures.metaReportsAvailable.seasonId
        selectedPartSlot = .face
      case "league-privacy-gate":
        activeTab = .reports
        activeReportSection = .matrix
        metaReports = DebugLeagueFixtures.metaReportsPrivacyGate
        selectedMetaSeasonId = DebugLeagueFixtures.metaReportsPrivacyGate.seasonId
      default:
        break
      }
    }
  #endif

  // MARK: - Loaders

  private func loadLeaderboard() async {
    loadGeneration &+= 1
    let generation = loadGeneration
    isLoading = true
    errorMessage = nil
    defer {
      if generation == loadGeneration {
        isLoading = false
      }
    }

    do {
      let fetched = try await fetcher.fetchLeaderboard()
      guard generation == loadGeneration else { return }
      leaderboard = fetched
    } catch {
      guard generation == loadGeneration else { return }
      handleFetchError(error)
    }
  }

  private func loadHallOfFame(seasonId: String?) async {
    loadGeneration &+= 1
    let generation = loadGeneration
    isLoading = true
    errorMessage = nil
    defer {
      if generation == loadGeneration {
        isLoading = false
      }
    }

    do {
      let fetched = try await fetcher.fetchHallOfFame(seasonId: seasonId)
      guard generation == loadGeneration else { return }
      hallOfFame = fetched
      selectedHallSeasonId = fetched.seasonId
    } catch {
      guard generation == loadGeneration else { return }
      handleFetchError(error)
    }
  }

  private func loadMetaReports(seasonId: String?) async {
    loadGeneration &+= 1
    let generation = loadGeneration
    isLoading = true
    errorMessage = nil
    defer {
      if generation == loadGeneration {
        isLoading = false
      }
    }

    do {
      let fetched = try await fetcher.fetchMetaReports(seasonId: seasonId)
      guard generation == loadGeneration else { return }
      metaReports = fetched
      selectedMetaSeasonId = fetched.seasonId
      if selectedMatrixPair == nil && fetched.isAvailable {
        selectedMatrixPair = MatrixPair(pick: .radical, opponent: .liberal)
      }
    } catch {
      guard generation == loadGeneration else { return }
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
