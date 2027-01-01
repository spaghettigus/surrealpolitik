/// Modular stage & UI/UX customization categories:
/// - `theme`: Theater Backdrop / Arch, Curtains & Floorboards
/// - `podium`: Personal Debate Lectern / Podium (shown beside your avatar in matches & showcases)
/// - `lighting`: Native SwiftUI Stage Lighting & Atmospheric Effects
/// - `chrome`: UI Paper / Chrome (Playbill Marquee Header, bottom cards, HUD pills, modal sheets)
/// - `pinwheel`: Brass Pinwheel wheel finish, filigree rim, and center spindle hub
public enum StagePartSlot: String, CaseIterable, Codable, Hashable, Sendable {
  case theme
  case podium
  case lighting
  case chrome
  case pinwheel
}

/// Wire compatibility enum retained for forward-compatible decoding of `WireMatchStage`.
/// Live debates always render 100% of the active player's own stage & UI theme (no 50/50 flip).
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
  /// `true` for dark-velvet nocturnal stages (e.g. Midnight Grand Opera) so spotlight/overlay contrast adapts.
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

/// Data-driven catalog entry for one personal debate podium / lectern.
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

/// Data-driven catalog entry for customizable UI Paper / Chrome across headers, sheets, and HUD pills.
public struct StageChromeItem: Equatable, Hashable, Codable, Sendable, Identifiable {
  public let id: String
  public let displayName: String
  public let shortLabel: String
  public let subtitle: String
  public let unlock: CosmeticUnlock
  public let isDarkChrome: Bool

  public init(
    id: String,
    displayName: String,
    shortLabel: String,
    subtitle: String,
    unlock: CosmeticUnlock,
    isDarkChrome: Bool
  ) {
    self.id = id
    self.displayName = displayName
    self.shortLabel = shortLabel
    self.subtitle = subtitle
    self.unlock = unlock
    self.isDarkChrome = isDarkChrome
  }
}

/// Data-driven catalog entry for customizable Brass Pinwheel wheel finish & center spindle styling.
public struct StagePinwheelItem: Equatable, Hashable, Codable, Sendable, Identifiable {
  public let id: String
  public let displayName: String
  public let shortLabel: String
  public let subtitle: String
  public let unlock: CosmeticUnlock
  public let isDarkDial: Bool

  public init(
    id: String,
    displayName: String,
    shortLabel: String,
    subtitle: String,
    unlock: CosmeticUnlock,
    isDarkDial: Bool
  ) {
    self.id = id
    self.displayName = displayName
    self.shortLabel = shortLabel
    self.subtitle = subtitle
    self.unlock = unlock
    self.isDarkDial = isDarkDial
  }
}

/// Data-driven catalog entry for unlockable top debate-prompt sign & banner styles.
public struct StageSignStyleItem: Equatable, Hashable, Codable, Sendable, Identifiable {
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

/// One-tap full-stage preset combining all stage & UI/UX slots cleanly.
public struct StagePreset: Equatable, Hashable, Codable, Sendable, Identifiable {
  public let id: String
  public let displayName: String
  public let shortLabel: String
  public let look: StageLook
  public let unlock: CosmeticUnlock

  public init(
    id: String,
    displayName: String,
    shortLabel: String,
    look: StageLook,
    unlock: CosmeticUnlock
  ) {
    self.id = id
    self.displayName = displayName
    self.shortLabel = shortLabel
    self.look = look
    self.unlock = unlock
  }
}

/// Single authoritative catalog of free-base and Content Pass modular stages, podiums, lighting,
/// UI chrome, and Brass Pinwheel finishes.
public enum StageCatalog {
  public static let standardBroadsheetId = "standard_broadsheet"
  public static let parlorEmeraldId = "parlor_emerald"
  public static let midnightGrandOperaId = "midnight_grand_opera"

  public static let broadsheetLecternId = "broadsheet_lectern"
  public static let speakeasyPodiumId = "speakeasy_podium"
  public static let grandOperaPodiumId = "grand_opera_podium"

  public static let parlorDaylightId = "parlor_daylight"
  public static let emeraldGaslightId = "emerald_gaslight"
  public static let gildedFootlightsId = "gilded_footlights"

  public static let fineCottonChromeId = "fine_cotton"
  public static let parchmentGildedChromeId = "parchment_gilded"
  public static let velvetPlaybillChromeId = "velvet_playbill"

  public static let classicVellumPinwheelId = "classic_vellum"
  public static let brassFiligreePinwheelId = "brass_filigree"
  public static let gildedOperaPinwheelId = "gilded_opera"

  public static let hangingSignId = "hanging_sign"
  public static let expandingCurtainSignId = "expanding_curtain"
  public static let marqueeBannerSignId = "marquee_banner"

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
      id: parlorEmeraldId,
      displayName: "Parlor Emerald Speakeasy",
      shortLabel: "Speakeasy",
      subtitle: "1920s Art Deco emerald velvet drapes, brass sunburst arch & inlaid walnut floor",
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 5),
      isDarkBackdrop: true
    ),
    StageThemeItem(
      id: midnightGrandOperaId,
      displayName: "Midnight Grand Opera",
      shortLabel: "Grand Opera",
      subtitle: "Gilded Art Deco arch, crimson velvet drapes & mahogany planks",
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 20),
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
      id: speakeasyPodiumId,
      displayName: "Speakeasy Brass Podium",
      shortLabel: "Brass Podium",
      subtitle: "Fluted emerald lacquer lectern, hammered brass trim & jazz ribbon mic",
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 5)
    ),
    StagePodiumItem(
      id: grandOperaPodiumId,
      displayName: "Grand Opera Podium",
      shortLabel: "Opera Podium",
      subtitle: "Carved mahogany, crimson velvet runner & gilded sunburst",
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 15)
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
      id: emeraldGaslightId,
      displayName: "Emerald Gaslight",
      shortLabel: "Gaslight",
      subtitle: "Warm 1920s speakeasy gaslight beams & rising champagne motes",
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 5)
    ),
    StageLightingItem(
      id: gildedFootlightsId,
      displayName: "Gilded Footlights",
      shortLabel: "Footlights",
      subtitle: "Warm theatrical footlight glow, twin beams & gold motes",
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 20)
    ),
  ]

  public static let allSignStyles: [StageSignStyleItem] = [
    StageSignStyleItem(
      id: hangingSignId,
      displayName: "Hanging Vaudeville Placard",
      shortLabel: "Hanging Sign",
      subtitle: "Brass-roped notched vaudeville debate placard",
      unlock: .baseFree
    ),
    StageSignStyleItem(
      id: expandingCurtainSignId,
      displayName: "Expanding Pleated Curtain",
      shortLabel: "Pleated Curtain",
      subtitle: "Expanding pleated proscenium valance with gold bullion fringe",
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 4)
    ),
    StageSignStyleItem(
      id: marqueeBannerSignId,
      displayName: "Broadsheet Marquee Ribbon",
      shortLabel: "Marquee Banner",
      subtitle: "Swallowtail broadsheet marquee ribbon with Art Deco brass studs",
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 10)
    ),
  ]

  public static let allChromes: [StageChromeItem] = [
    StageChromeItem(
      id: fineCottonChromeId,
      displayName: "Fine Cotton Broadsheet",
      shortLabel: "Fine Cotton",
      subtitle: "Crisp archival white cotton vellum, hairline rules & espresso ink",
      unlock: .baseFree,
      isDarkChrome: false
    ),
    StageChromeItem(
      id: parchmentGildedChromeId,
      displayName: "Gilded Parchment",
      shortLabel: "Parchment",
      subtitle: "Warm antiqued broadsheet stock with burnished brass double-rules",
      unlock: .passFreeLevel(seasonId: PassCatalog.season1Id, level: 10),
      isDarkChrome: false
    ),
    StageChromeItem(
      id: velvetPlaybillChromeId,
      displayName: "Velvet Playbill",
      shortLabel: "Velvet Ink",
      subtitle: "Lacquered midnight-velvet playbill chrome with gilded brass rules",
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 20),
      isDarkChrome: true
    ),
  ]

  public static let allPinwheels: [StagePinwheelItem] = [
    StagePinwheelItem(
      id: classicVellumPinwheelId,
      displayName: "Classic Vellum Wheel",
      shortLabel: "Classic",
      subtitle: "Crisp broadsheet cotton wedges with burnished brass center spindle",
      unlock: .baseFree,
      isDarkDial: false
    ),
    StagePinwheelItem(
      id: brassFiligreePinwheelId,
      displayName: "Antique Brass Wheel",
      shortLabel: "Antique Brass",
      subtitle: "Warm gilded parchment wedges & engraved double-filigree brass hub",
      unlock: .passFreeLevel(seasonId: PassCatalog.season1Id, level: 15),
      isDarkDial: false
    ),
    StagePinwheelItem(
      id: gildedOperaPinwheelId,
      displayName: "Midnight Opera Wheel",
      shortLabel: "Opera Dial",
      subtitle: "Lacquered midnight-indigo dial with champagne gold filigree spokes",
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 20),
      isDarkDial: true
    ),
  ]

  public static let allPresets: [StagePreset] = [
    StagePreset(
      id: standardBroadsheetId,
      displayName: "Standard Broadsheet Set",
      shortLabel: "Broadsheet",
      look: .standardBroadsheet,
      unlock: .baseFree
    ),
    StagePreset(
      id: parlorEmeraldId,
      displayName: "Parlor Emerald Speakeasy Set",
      shortLabel: "Speakeasy",
      look: .parlorEmeraldSpeakeasy,
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 10)
    ),
    StagePreset(
      id: midnightGrandOperaId,
      displayName: "Midnight Grand Opera Set",
      shortLabel: "Grand Opera",
      look: .midnightGrandOpera,
      unlock: .passPaidLevel(seasonId: PassCatalog.season1Id, level: 20)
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

  public static func chrome(id: String) -> StageChromeItem? {
    allChromes.first { $0.id == id }
  }

  public static func pinwheel(id: String) -> StagePinwheelItem? {
    allPinwheels.first { $0.id == id }
  }

  public static func signStyle(id: String) -> StageSignStyleItem? {
    allSignStyles.first { $0.id == id }
  }

  public static func isFreeBaseSignStyle(id: String) -> Bool {
    signStyle(id: id)?.unlock.isFreeBase == true
  }

  public static func isFreeBase(slot: StagePartSlot, id: String) -> Bool {
    switch slot {
    case .theme: theme(id: id)?.unlock.isFreeBase == true
    case .podium: podium(id: id)?.unlock.isFreeBase == true
    case .lighting: lighting(id: id)?.unlock.isFreeBase == true
    case .chrome: chrome(id: id)?.unlock.isFreeBase == true
    case .pinwheel: pinwheel(id: id)?.unlock.isFreeBase == true
    }
  }
}

/// Forward-compatible player stage & UI/UX presentation configuration.
/// Strictly additive optional fields (`curtainColor`, `signStyleId`) decode cleanly from older
/// saves and JSONB rows with zero database migrations.
public struct StageLook: Equatable, Hashable, Codable, Sendable {
  public static let standardBroadsheet = StageLook(
    themeId: StageCatalog.standardBroadsheetId,
    podiumId: StageCatalog.broadsheetLecternId,
    lightingId: StageCatalog.parlorDaylightId,
    chromeId: StageCatalog.fineCottonChromeId,
    pinwheelId: StageCatalog.classicVellumPinwheelId,
    curtainColor: nil,
    signStyleId: StageCatalog.hangingSignId
  )

  public static let parlorEmeraldSpeakeasy = StageLook(
    themeId: StageCatalog.parlorEmeraldId,
    podiumId: StageCatalog.speakeasyPodiumId,
    lightingId: StageCatalog.emeraldGaslightId,
    chromeId: StageCatalog.parchmentGildedChromeId,
    pinwheelId: StageCatalog.brassFiligreePinwheelId,
    curtainColor: 0x104A38,
    signStyleId: StageCatalog.expandingCurtainSignId
  )

  public static let midnightGrandOpera = StageLook(
    themeId: StageCatalog.midnightGrandOperaId,
    podiumId: StageCatalog.grandOperaPodiumId,
    lightingId: StageCatalog.gildedFootlightsId,
    chromeId: StageCatalog.velvetPlaybillChromeId,
    pinwheelId: StageCatalog.gildedOperaPinwheelId,
    curtainColor: nil,
    signStyleId: StageCatalog.marqueeBannerSignId
  )

  public var themeId: String
  public var podiumId: String
  public var lightingId: String
  public var chromeId: String
  public var pinwheelId: String
  /// Optional custom curtain & proscenium fabric tint (`0xRRGGBB`), clamped to the WCAG AAA
  /// (`>= 7.0:1`) curtain gamut via `TintGamut.clampCurtainRGB(_:)`. `nil` uses the theme's native art.
  public var curtainColor: Int?
  /// Unlockable top debate-prompt presentation style (`"hanging_sign"`, `"expanding_curtain"`, `"marquee_banner"`).
  public var signStyleId: String

  public init(
    themeId: String = StageCatalog.standardBroadsheetId,
    podiumId: String = StageCatalog.broadsheetLecternId,
    lightingId: String = StageCatalog.parlorDaylightId,
    chromeId: String = StageCatalog.fineCottonChromeId,
    pinwheelId: String = StageCatalog.classicVellumPinwheelId,
    curtainColor: Int? = nil,
    signStyleId: String = StageCatalog.hangingSignId
  ) {
    self.themeId = themeId
    self.podiumId = podiumId
    self.lightingId = lightingId
    self.chromeId = chromeId
    self.pinwheelId = pinwheelId
    self.curtainColor = curtainColor
    self.signStyleId = signStyleId
  }

  private enum CodingKeys: String, CodingKey {
    case themeId
    case podiumId
    case lightingId
    case chromeId
    case pinwheelId
    case curtainColor
    case signStyleId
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
    self.chromeId =
      try container.decodeIfPresent(String.self, forKey: .chromeId)
      ?? StageCatalog.fineCottonChromeId
    self.pinwheelId =
      try container.decodeIfPresent(String.self, forKey: .pinwheelId)
      ?? StageCatalog.classicVellumPinwheelId
    self.curtainColor = try container.decodeIfPresent(Int.self, forKey: .curtainColor)
    self.signStyleId =
      try container.decodeIfPresent(String.self, forKey: .signStyleId)
      ?? StageCatalog.hangingSignId
  }

  public func value(for slot: StagePartSlot) -> String {
    switch slot {
    case .theme: themeId
    case .podium: podiumId
    case .lighting: lightingId
    case .chrome: chromeId
    case .pinwheel: pinwheelId
    }
  }

  public mutating func setValue(_ value: String, for slot: StagePartSlot) {
    switch slot {
    case .theme: themeId = value
    case .podium: podiumId = value
    case .lighting: lightingId = value
    case .chrome: chromeId = value
    case .pinwheel: pinwheelId = value
    }
  }

  /// Validated custom curtain tint ready for rendering (clamped to WCAG AAA `>= 7.0:1`), or `nil`
  /// when using the theme's native drapes.
  public var resolvedCurtainRGB: Int? {
    curtainColor.map { TintGamut.clampCurtainRGB($0) }
  }

  /// Every unknown stage or UI part (or out-of-gamut custom curtain tint) reported honestly for
  /// server validation without silent repair.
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
    if StageCatalog.chrome(id: chromeId) == nil {
      issues["stage.chrome"] = chromeId
    }
    if StageCatalog.pinwheel(id: pinwheelId) == nil {
      issues["stage.pinwheel"] = pinwheelId
    }
    if StageCatalog.signStyle(id: signStyleId) == nil {
      issues["stage.signStyle"] = signStyleId
    }
    if let curtainColor, !TintGamut.isAllowedCurtainRGB(curtainColor) {
      issues["stage.curtainColor"] = TintGamut.hexString(for: curtainColor)
    }
    return issues
  }

  public var isValid: Bool {
    unknownParts.isEmpty
  }

  /// Replaces only unknown future stage part IDs or out-of-gamut curtain colors with safe defaults
  /// while preserving all known free and Pass stage IDs intact so server ownership checks still catch
  /// unowned gear.
  public func sanitizedForUnknownParts() -> StageLook {
    StageLook(
      themeId: StageCatalog.theme(id: themeId) != nil ? themeId : StageCatalog.standardBroadsheetId,
      podiumId: StageCatalog.podium(id: podiumId) != nil
        ? podiumId : StageCatalog.broadsheetLecternId,
      lightingId: StageCatalog.lighting(id: lightingId) != nil
        ? lightingId : StageCatalog.parlorDaylightId,
      chromeId: StageCatalog.chrome(id: chromeId) != nil
        ? chromeId : StageCatalog.fineCottonChromeId,
      pinwheelId: StageCatalog.pinwheel(id: pinwheelId) != nil
        ? pinwheelId : StageCatalog.classicVellumPinwheelId,
      curtainColor: curtainColor.map { TintGamut.clampCurtainRGB($0) },
      signStyleId: StageCatalog.signStyle(id: signStyleId) != nil
        ? signStyleId : StageCatalog.hangingSignId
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

  public var resolvedChromeForRendering: StageChromeItem {
    StageCatalog.chrome(id: chromeId) ?? StageCatalog.allChromes[0]
  }

  public var resolvedPinwheelForRendering: StagePinwheelItem {
    StageCatalog.pinwheel(id: pinwheelId) ?? StageCatalog.allPinwheels[0]
  }

  public var resolvedSignStyleForRendering: StageSignStyleItem {
    StageCatalog.signStyle(id: signStyleId) ?? StageCatalog.allSignStyles[0]
  }

  /// Every equipped stage/UI unlock not currently owned under `entitlements`.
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
    if let c = StageCatalog.chrome(id: chromeId),
      !PassProgressEngine.isOwned(unlock: c.unlock, entitlements: entitlements)
    {
      locked.append(c.unlock)
    }
    if let w = StageCatalog.pinwheel(id: pinwheelId),
      !PassProgressEngine.isOwned(unlock: w.unlock, entitlements: entitlements)
    {
      locked.append(w.unlock)
    }
    if let s = StageCatalog.signStyle(id: signStyleId),
      !PassProgressEngine.isOwned(unlock: s.unlock, entitlements: entitlements)
    {
      locked.append(s.unlock)
    }
    return locked
  }

  public var lockedCount: Int {
    lockedStageUnlocks().count
  }

  /// Map of `stage.<slot> -> itemId` for every equipped stage/UI part not owned under `entitlements`.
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
    if let c = StageCatalog.chrome(id: chromeId),
      !PassProgressEngine.isOwned(unlock: c.unlock, entitlements: entitlements)
    {
      unowned["stage.chrome"] = c.id
    }
    if let w = StageCatalog.pinwheel(id: pinwheelId),
      !PassProgressEngine.isOwned(unlock: w.unlock, entitlements: entitlements)
    {
      unowned["stage.pinwheel"] = w.id
    }
    if let s = StageCatalog.signStyle(id: signStyleId),
      !PassProgressEngine.isOwned(unlock: s.unlock, entitlements: entitlements)
    {
      unowned["stage.signStyle"] = s.id
    }
    return unowned
  }
}

/// Legacy deterministic coin flip retained for backward-compatible library exports.
/// Active debates always render 100% of each player's own equipped stage & UI/UX theme.
public enum StageHostCoinFlip {
  public static func pickHost<R: RandomNumberGenerator>(using rng: inout R) -> PlayerSeat {
    Bool.random(using: &rng) ? .playerOne : .playerTwo
  }

  public static func relativeHost(hostSeat: PlayerSeat, viewer: PlayerSeat) -> RelativeStageHost {
    hostSeat == viewer ? .you : .opponent
  }
}
