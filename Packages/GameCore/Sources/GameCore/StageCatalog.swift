/// Modular stage customization categories (Backdrop/Arch + Curtains + Floor theme, Podium, Lighting).
public enum StagePartSlot: String, CaseIterable, Codable, Hashable, Sendable {
  case theme
  case podium
  case lighting
}

/// Which player's Home stage hosts an online debate (50/50 fair coin flip; zero gameplay bonuses).
public enum RelativeStageHost: String, CaseIterable, Codable, Hashable, Sendable {
  case you
  case opponent
}

/// Data-driven catalog entry for one modular theater stage theme (Backdrop/Arch, Curtains, Floor).
public struct StageThemeItem: Equatable, Hashable, Codable, Sendable, Identifiable {
  public let id: String
  public let displayName: String
  public let shortLabel: String
  public let subtitle: String
  public let unlock: CosmeticUnlock
  /// `true` for dark-velvet nocturnal stages (e.g. Midnight Grand Opera) so HUD chrome adapts contrast.
  public let isDarkBackdrop: Bool

  public init(
    id: String,
    displayName: String,
    shortLabel: String,
    subtitle: String,
    unlock: CosmeticUnlock,
    isDarkBackdrop: Bool
  ) {
    self.id = id
    self.displayName = displayName
    self.shortLabel = shortLabel
    self.subtitle = subtitle
    self.unlock = unlock
    self.isDarkBackdrop = isDarkBackdrop
  }
}

/// Data-driven catalog entry for one personal debate podium / lectern (always carried onto Home & Away stages).
public struct StagePodiumItem: Equatable, Hashable, Codable, Sendable, Identifiable {
  public let id: String
  public let displayName: String
  public let shortLabel: String
  public let subtitle: String
  public let unlock: CosmeticUnlock

  public init(
    id: String,
    displayName: String,
    shortLabel: String,
    subtitle: String,
    unlock: CosmeticUnlock
  ) {
    self.id = id
    self.displayName = displayName
    self.shortLabel = shortLabel
    self.subtitle = subtitle
    self.unlock = unlock
  }
}

/// Data-driven catalog entry for native SwiftUI stage lighting & atmospheric effects.
public struct StageLightingItem: Equatable, Hashable, Codable, Sendable, Identifiable {
  public let id: String
  public let displayName: String
  public let shortLabel: String
  public let subtitle: String
  public let unlock: CosmeticUnlock

  public init(
    id: String,
    displayName: String,
    shortLabel: String,
    subtitle: String,
    unlock: CosmeticUnlock
  ) {
    self.id = id
    self.displayName = displayName
    self.shortLabel = shortLabel
    self.subtitle = subtitle
    self.unlock = unlock
  }
}

/// Single authoritative catalog of free-base and Content Pass modular stages, podiums, and lighting.
public enum StageCatalog {
  public static let standardBroadsheetId = "standard_broadsheet"
  public static let midnightGrandOperaId = "midnight_grand_opera"

  public static let broadsheetLecternId = "broadsheet_lectern"
  public static let grandOperaPodiumId = "grand_opera_podium"

  public static let parlorDaylightId = "parlor_daylight"
  public static let gildedFootlightsId = "gilded_footlights"

  public static let allThemes: [StageThemeItem] = [
    StageThemeItem(
      id: standardBroadsheetId,
      displayName: "Standard Broadsheet",
      shortLabel: "Broadsheet",
      subtitle: "Free base theater · Fine Cotton arch & engraved floorboards",
      unlock: .baseFree,
      isDarkBackdrop: false
    ),
    StageThemeItem(
      id: midnightGrandOperaId,
      displayName: "Midnight Grand Opera",
      shortLabel: "Grand Opera",
      subtitle: "Gilded Art Deco arch, crimson velvet drapes & mahogany planks",
      unlock: .passLevel(seasonId: PassCatalog.season1Id, level: 11),
      isDarkBackdrop: true
    ),
  ]

  public static let allPodiums: [StagePodiumItem] = [
    StagePodiumItem(
      id: broadsheetLecternId,
      displayName: "Broadsheet Lectern",
      shortLabel: "Oak Lectern",
      subtitle: "Hand-inked honey oak, brass microphone & press seal",
      unlock: .baseFree
    ),
    StagePodiumItem(
      id: grandOperaPodiumId,
      displayName: "Grand Opera Podium",
      shortLabel: "Opera Podium",
      subtitle: "Carved mahogany, crimson velvet runner & gilded sunburst",
      unlock: .passLevel(seasonId: PassCatalog.season1Id, level: 9)
    ),
  ]

  public static let allLighting: [StageLightingItem] = [
    StageLightingItem(
      id: parlorDaylightId,
      displayName: "Parlor Daylight",
      shortLabel: "Daylight",
      subtitle: "Crisp gallery daylight with subtle winner spotlight cone",
      unlock: .baseFree
    ),
    StageLightingItem(
      id: gildedFootlightsId,
      displayName: "Gilded Footlights",
      shortLabel: "Footlights",
      subtitle: "Warm theatrical footlight glow, twin beams & gold motes",
      unlock: .passLevel(seasonId: PassCatalog.season1Id, level: 11)
    ),
  ]

  public static func theme(id: String) -> StageThemeItem? {
    allThemes.first { $0.id == id }
  }

  public static func podium(id: String) -> StagePodiumItem? {
    allPodiums.first { $0.id == id }
  }

  public static func lighting(id: String) -> StageLightingItem? {
    allLighting.first { $0.id == id }
  }

  public static func isFreeBase(slot: StagePartSlot, id: String) -> Bool {
    switch slot {
    case .theme: theme(id: id)?.unlock.isFreeBase == true
    case .podium: podium(id: id)?.unlock.isFreeBase == true
    case .lighting: lighting(id: id)?.unlock.isFreeBase == true
    }
  }
}

/// Forward-compatible player stage configuration (Home theater theme, personal podium, lighting).
/// Missing keys on decode default cleanly to Standard Broadsheet so older payloads never break.
public struct StageLook: Equatable, Hashable, Codable, Sendable {
  public static let standardBroadsheet = StageLook(
    themeId: StageCatalog.standardBroadsheetId,
    podiumId: StageCatalog.broadsheetLecternId,
    lightingId: StageCatalog.parlorDaylightId
  )

  public static let midnightGrandOpera = StageLook(
    themeId: StageCatalog.midnightGrandOperaId,
    podiumId: StageCatalog.grandOperaPodiumId,
    lightingId: StageCatalog.gildedFootlightsId
  )

  public var themeId: String
  public var podiumId: String
  public var lightingId: String

  public init(
    themeId: String = StageCatalog.standardBroadsheetId,
    podiumId: String = StageCatalog.broadsheetLecternId,
    lightingId: String = StageCatalog.parlorDaylightId
  ) {
    self.themeId = themeId
    self.podiumId = podiumId
    self.lightingId = lightingId
  }

  private enum CodingKeys: String, CodingKey {
    case themeId
    case podiumId
    case lightingId
  }

  public init(from decoder: any Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.themeId =
      try container.decodeIfPresent(String.self, forKey: .themeId)
      ?? StageCatalog.standardBroadsheetId
    self.podiumId =
      try container.decodeIfPresent(String.self, forKey: .podiumId)
      ?? StageCatalog.broadsheetLecternId
    self.lightingId =
      try container.decodeIfPresent(String.self, forKey: .lightingId)
      ?? StageCatalog.parlorDaylightId
  }

  public func value(for slot: StagePartSlot) -> String {
    switch slot {
    case .theme: themeId
    case .podium: podiumId
    case .lighting: lightingId
    }
  }

  public mutating func setValue(_ value: String, for slot: StagePartSlot) {
    switch slot {
    case .theme: themeId = value
    case .podium: podiumId = value
    case .lighting: lightingId = value
    }
  }

  /// Every unknown stage part reported honestly for server validation without silent repair.
  public var unknownParts: [String: String] {
    var issues: [String: String] = [:]
    if StageCatalog.theme(id: themeId) == nil {
      issues["stage.theme"] = themeId
    }
    if StageCatalog.podium(id: podiumId) == nil {
      issues["stage.podium"] = podiumId
    }
    if StageCatalog.lighting(id: lightingId) == nil {
      issues["stage.lighting"] = lightingId
    }
    return issues
  }

  public var isValid: Bool {
    unknownParts.isEmpty
  }

  /// Replaces only unknown future stage part IDs with free defaults while preserving all known
  /// free and Pass stage IDs intact so server ownership checks still catch unowned gear.
  public func sanitizedForUnknownParts() -> StageLook {
    StageLook(
      themeId: StageCatalog.theme(id: themeId) != nil ? themeId : StageCatalog.standardBroadsheetId,
      podiumId: StageCatalog.podium(id: podiumId) != nil
        ? podiumId : StageCatalog.broadsheetLecternId,
      lightingId: StageCatalog.lighting(id: lightingId) != nil
        ? lightingId : StageCatalog.parlorDaylightId
    )
  }

  public var resolvedThemeForRendering: StageThemeItem {
    StageCatalog.theme(id: themeId) ?? StageCatalog.allThemes[0]
  }

  public var resolvedPodiumForRendering: StagePodiumItem {
    StageCatalog.podium(id: podiumId) ?? StageCatalog.allPodiums[0]
  }

  public var resolvedLightingForRendering: StageLightingItem {
    StageCatalog.lighting(id: lightingId) ?? StageCatalog.allLighting[0]
  }

  /// Every equipped stage unlock not currently owned under `entitlements`.
  public func lockedStageUnlocks(entitlements: [String: PassEntitlement] = [:]) -> [CosmeticUnlock]
  {
    var locked: [CosmeticUnlock] = []
    if let t = StageCatalog.theme(id: themeId),
      !PassProgressEngine.isOwned(unlock: t.unlock, entitlements: entitlements)
    {
      locked.append(t.unlock)
    }
    if let p = StageCatalog.podium(id: podiumId),
      !PassProgressEngine.isOwned(unlock: p.unlock, entitlements: entitlements)
    {
      locked.append(p.unlock)
    }
    if let l = StageCatalog.lighting(id: lightingId),
      !PassProgressEngine.isOwned(unlock: l.unlock, entitlements: entitlements)
    {
      locked.append(l.unlock)
    }
    return locked
  }

  public var lockedCount: Int {
    lockedStageUnlocks().count
  }

  /// Map of `stage.<slot> -> itemId` for every equipped stage part not owned under `entitlements`.
  public func unownedStageReasons(entitlements: [String: PassEntitlement] = [:]) -> [String: String]
  {
    var unowned: [String: String] = [:]
    if let t = StageCatalog.theme(id: themeId),
      !PassProgressEngine.isOwned(unlock: t.unlock, entitlements: entitlements)
    {
      unowned["stage.theme"] = t.id
    }
    if let p = StageCatalog.podium(id: podiumId),
      !PassProgressEngine.isOwned(unlock: p.unlock, entitlements: entitlements)
    {
      unowned["stage.podium"] = p.id
    }
    if let l = StageCatalog.lighting(id: lightingId),
      !PassProgressEngine.isOwned(unlock: l.unlock, entitlements: entitlements)
    {
      unowned["stage.lighting"] = l.id
    }
    return unowned
  }
}

/// Deterministic, fair 50/50 Home/Away stage host coin flip (zero gameplay bonuses).
public enum StageHostCoinFlip {
  public static func pickHost<R: RandomNumberGenerator>(using rng: inout R) -> PlayerSeat {
    Bool.random(using: &rng) ? .playerOne : .playerTwo
  }

  /// Projects the server-chosen host seat relative to a viewer seat (`you` vs `opponent`).
  public static func relativeHost(hostSeat: PlayerSeat, viewer: PlayerSeat) -> RelativeStageHost {
    hostSeat == viewer ? .you : .opponent
  }
}
