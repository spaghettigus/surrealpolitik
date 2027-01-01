import Foundation

/// 4-tier 1920s Printing Press Object Mastery ladder earned by wearing an item or debating on a
/// stage across completed human debates. Keeps storage compact (~4 KB max per player in
/// `user_item_mastery`) while rewarding mastery with curated colorways and Custom Ink access.
public enum ObjectMasteryTier: Int, CaseIterable, Codable, Hashable, Sendable, Comparable {
  /// 0 debates worn: Artist Original colorway (Preset #1) unlocked on acquire.
  case proofSheet = 0
  /// 3 debates worn: Curated Artist Variety #2 unlocked.
  case secondEdition = 1
  /// 8 debates worn: Curated Artist Variety #3 unlocked.
  case rotogravure = 2
  /// 15 debates worn: Full Custom Ink Hue Wheel + Auto/Custom Shading Drawer unlocked.
  case handInkedOriginal = 3

  public static func < (lhs: ObjectMasteryTier, rhs: ObjectMasteryTier) -> Bool {
    lhs.rawValue < rhs.rawValue
  }

  public var displayName: String {
    switch self {
    case .proofSheet: "Proof Sheet"
    case .secondEdition: "Second Edition"
    case .rotogravure: "Rotogravure"
    case .handInkedOriginal: "Hand-Inked Original"
    }
  }

  public var shortLabel: String {
    switch self {
    case .proofSheet: "Proof"
    case .secondEdition: "2nd Ed."
    case .rotogravure: "Rotogravure"
    case .handInkedOriginal: "Hand-Inked"
    }
  }

  /// Minimum completed debates wearing this wearable item to reach this tier.
  public var requiredDebates: Int {
    switch self {
    case .proofSheet: 0
    case .secondEdition: 3
    case .rotogravure: 8
    case .handInkedOriginal: 15
    }
  }

  public var nextTier: ObjectMasteryTier? {
    ObjectMasteryTier(rawValue: rawValue + 1)
  }
}

/// Pure deterministic Printing Press Object Mastery rules shared by GameUI Wardrobe & Server.
public enum ObjectMasteryEngine {
  /// Completed debates on a theater stage theme required to unlock Custom Curtain Ink.
  public static let stageCurtainInkDebatesRequired = 10

  /// Canonical storage key for a wearable slot item (`"<slot>:<itemId>"`).
  public static func wearableKey(slot: CandidatePartSlot, itemId: String) -> String {
    "\(slot.rawValue):\(itemId)"
  }

  /// Canonical storage key for a theater stage theme (`"stage:<themeId>"`).
  public static func stageThemeKey(themeId: String) -> String {
    "stage:\(themeId)"
  }

  /// Every non-"none" mastery key actively worn by a candidate + stage in a completed debate.
  public static func equippedKeys(
    look: CandidateLook,
    stageLook: StageLook
  ) -> [String] {
    var keys: [String] = []
    for slot in CandidatePartSlot.wearableSlots {
      let itemId = look.value(for: slot)
      guard itemId != "none",
        CosmeticCatalog.item(slot: slot, id: itemId) != nil
      else { continue }
      keys.append(wearableKey(slot: slot, itemId: itemId))
    }
    if StageCatalog.theme(id: stageLook.themeId) != nil {
      keys.append(stageThemeKey(themeId: stageLook.themeId))
    }
    return keys
  }

  /// Current Printing Press tier for a wearable item given completed debate count.
  public static func tier(forDebates debates: Int) -> ObjectMasteryTier {
    let clamped = max(0, debates)
    if clamped >= ObjectMasteryTier.handInkedOriginal.requiredDebates {
      return .handInkedOriginal
    }
    if clamped >= ObjectMasteryTier.rotogravure.requiredDebates {
      return .rotogravure
    }
    if clamped >= ObjectMasteryTier.secondEdition.requiredDebates {
      return .secondEdition
    }
    return .proofSheet
  }

  /// Required mastery tier for a 0-indexed artist preset chip (`0` = Original, `1` = Variety #2, `2` = Variety #3).
  public static func requiredTier(forPresetIndex index: Int) -> ObjectMasteryTier {
    switch index {
    case ...0: .proofSheet
    case 1: .secondEdition
    default: .rotogravure
    }
  }

  /// Whether artist preset index `0`, `1`, or `2` is unlocked for a wearable item.
  public static func isPresetUnlocked(presetIndex: Int, debates: Int) -> Bool {
    tier(forDebates: debates) >= requiredTier(forPresetIndex: presetIndex)
  }

  /// Whether full Custom Ink Hue Wheel + Auto/Custom Shading is unlocked for a wearable item.
  public static func isCustomInkUnlocked(debates: Int) -> Bool {
    tier(forDebates: debates) >= .handInkedOriginal
  }

  /// Whether Custom Curtain Ink is unlocked for a theater stage theme.
  public static func isStageCurtainInkUnlocked(debates: Int) -> Bool {
    max(0, debates) >= stageCurtainInkDebatesRequired
  }

  /// Debates remaining until the next wearable Mastery tier (`0` when already Hand-Inked Original).
  public static func debatesUntilNextTier(debates: Int) -> Int {
    let clamped = max(0, debates)
    guard let next = tier(forDebates: clamped).nextTier else { return 0 }
    return max(0, next.requiredDebates - clamped)
  }

  /// Native curtain dye baked into a Stage Full Set preset (e.g. Parlor Emerald Speakeasy's
  /// `#104A38` drape) so owning that preset lets you equip its native look without extra mastery.
  public static func presetDefaultCurtainRGB(forThemeId themeId: String) -> Int? {
    StageCatalog.allPresets.first(where: { $0.look.themeId == themeId })?.look.curtainColor
  }

  /// Checks whether a candidate slot's active `(primaryRGB, shadingRGB)` ink choice is unlocked
  /// under the 4-tier Printing Press Object Mastery ladder (`0 / 3 / 8 / 15` completed debates).
  public static func isSlotInkMastered(
    slot: CandidatePartSlot,
    itemId: String,
    primaryRGB: Int?,
    shadingRGB: Int?,
    headId: String,
    headCustomRGB: Int?,
    mastery: [String: Int]
  ) -> Bool {
    guard primaryRGB != nil || shadingRGB != nil else { return true }
    guard slot != .eyes, slot != .silkColor, itemId != "none" else { return true }
    let debates = mastery[wearableKey(slot: slot, itemId: itemId)] ?? 0
    let presets = CosmeticCatalog.defaultPalettes(
      for: slot,
      itemId: itemId,
      headId: headId,
      headCustomRGB: headCustomRGB
    )
    if let matchedIndex = presets.firstIndex(where: {
      $0.primaryRGB == primaryRGB && $0.shadingRGB == shadingRGB
    }) {
      return isPresetUnlocked(presetIndex: matchedIndex, debates: debates)
    }
    return isCustomInkUnlocked(debates: debates)
  }

  /// Checks whether `stageLook.curtainColor` is either native/preset-default or unlocked by
  /// `stageCurtainInkDebatesRequired` (10) completed debates on `stageLook.themeId`.
  public static func isStageCurtainInkMastered(
    stageLook: StageLook,
    mastery: [String: Int]
  ) -> Bool {
    guard let rgb = stageLook.curtainColor else { return true }
    if presetDefaultCurtainRGB(forThemeId: stageLook.themeId) == rgb {
      return true
    }
    let debates = mastery[stageThemeKey(themeId: stageLook.themeId)] ?? 0
    return isStageCurtainInkUnlocked(debates: debates)
  }

  /// Authoritative mastery enforcement check shared by `MatchFlowModel` Wardrobe persistence and
  /// `Server` queue/challenge/rematch validation. Returns a map of unmastered ink slots (`empty`
  /// when every equipped variety and custom ink is mastered).
  public static func unmasteredInkReasons(
    look: CandidateLook,
    stageLook: StageLook,
    mastery: [String: Int]
  ) -> [String: String] {
    var reasons: [String: String] = [:]
    let headCustomRGB = look.tintRGB(for: .head)
    for slot in CandidatePartSlot.wearableSlots {
      let itemId = look.value(for: slot)
      let primaryRGB = look.tintRGB(for: slot)
      let shadingRGB = look.shadingTintRGB(for: slot)
      if !isSlotInkMastered(
        slot: slot,
        itemId: itemId,
        primaryRGB: primaryRGB,
        shadingRGB: shadingRGB,
        headId: look.head,
        headCustomRGB: headCustomRGB,
        mastery: mastery
      ) {
        reasons["\(slot.rawValue).ink"] = itemId
      }
    }
    if !isStageCurtainInkMastered(stageLook: stageLook, mastery: mastery) {
      reasons["stage.curtainColor"] = stageLook.themeId
    }
    return reasons
  }
}
