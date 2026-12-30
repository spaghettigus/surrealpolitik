import GameCore
import SwiftUI

/// Fixed 5-Slice Compass Dial with a rotating 144° steel-engraved brass shutter hood,
/// intentional 4-role 1920s print palette (Oxblood Personal ★, Antique Brass Party ⚑,
/// Prussian Indigo Rival ◆, Forest Verdigris Win), and Gazette 2pt outer-rim bonus seals.
/// - All 5 ideology wedges stay fixed at their compass positions:
///   Moderate 90° (6:00), Liberal 162° (8:24), Radical 234° (10:48),
///   Reactionary 306° (1:12), Conservative 18° (3:36).
/// - The 144° recessed hatched shutter rotates around `anchor` to mask the 2 locked wedges,
///   leaving a bright 216° open aperture for the 3 playable choices (no player outer arc).
/// - The sole outer arc is the rival's 216° Prussian Indigo window + pinned `◆ RIVAL` marker.
public struct BrassPinwheelView: View {
  public let anchor: Ideology
  public let playerBase: Ideology
  public let opponentBase: Ideology
  public let opponentAnchor: Ideology?
  public let opponentOptions: [Ideology]
  public let playerPartyBase: Ideology?
  public let opponentPartyBase: Ideology?
  public let focused: Ideology?
  public let lockedInPick: Ideology?
  public let rules: RuleSet
  public let diameter: CGFloat
  public let isEnabled: Bool
  public let onTapSlice: (Ideology) -> Void
  public let onTapCast: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var shutterRotationDegrees: Double

  public init(
    anchor: Ideology,
    playerBase: Ideology,
    opponentBase: Ideology,
    opponentAnchor: Ideology? = nil,
    opponentOptions: [Ideology] = [],
    playerPartyBase: Ideology? = nil,
    opponentPartyBase: Ideology? = nil,
    focused: Ideology?,
    lockedInPick: Ideology? = nil,
    rules: RuleSet,
    diameter: CGFloat,
    isEnabled: Bool = true,
    onTapSlice: @escaping (Ideology) -> Void,
    onTapCast: @escaping () -> Void
  ) {
    self.anchor = anchor
    self.playerBase = playerBase
    self.opponentBase = opponentBase
    self.opponentAnchor = opponentAnchor
    self.opponentOptions = opponentOptions
    self.playerPartyBase = playerPartyBase
    self.opponentPartyBase = opponentPartyBase
    self.focused = focused
    self.lockedInPick = lockedInPick
    self.rules = rules
    self.diameter = diameter
    self.isEnabled = isEnabled
    self.onTapSlice = onTapSlice
    self.onTapCast = onTapCast
    _shutterRotationDegrees = State(initialValue: Self.fixedCompassDegrees(for: anchor))
  }

  /// Canonical fixed compass angle in SwiftUI degrees (0° = 3:00, 90° = 6:00, 180° = 9:00, 270° = 12:00).
  /// Consecutive circle neighbors are always exactly ±72° apart.
  public static func fixedCompassDegrees(for ideology: Ideology) -> Double {
    switch ideology {
    case .moderate: 90.0
    case .liberal: 162.0
    case .radical: 234.0
    case .reactionary: 306.0
    case .conservative: 18.0
    }
  }

  /// Shortest unsigned angular distance in degrees `[0, 180]` between two angles.
  public static func shortestAngularDistance(from a: Double, to b: Double) -> Double {
    let diff = (b - a).truncatingRemainder(dividingBy: 360.0)
    let normalized = (diff + 540.0).truncatingRemainder(dividingBy: 360.0) - 180.0
    return abs(normalized)
  }

  private static func shortestSignedDelta(from current: Double, to target: Double) -> Double {
    let diff = (target - current).truncatingRemainder(dividingBy: 360.0)
    return (diff + 540.0).truncatingRemainder(dividingBy: 360.0) - 180.0
  }

  /// Fixed-compass slice metadata paired with its relative offset from `anchor`
  /// so `pinwheel.slot.*` accessibility identifiers remain stable for UI tests.
  private struct SliceSlot: Identifiable {
    let offset: Int
    let slotName: String
    let ideology: Ideology
    let centerDegrees: Double
    let isActive: Bool
    var id: Ideology { ideology }
  }

  private var slots: [SliceSlot] {
    Ideology.allCases.map { ideology in
      let rawDiff = (ideology.rawValue - anchor.rawValue + 5) % 5
      let offset: Int =
        switch rawDiff {
        case 0: 0
        case 1: 1
        case 2: 2
        case 3: -2
        default: -1
        }
      let slotName: String =
        switch offset {
        case 0: "center"
        case 1: "right"
        case -1: "left"
        case 2: "lockedRight"
        default: "lockedLeft"
        }
      return SliceSlot(
        offset: offset,
        slotName: slotName,
        ideology: ideology,
        centerDegrees: Self.fixedCompassDegrees(for: ideology),
        isActive: abs(offset) <= 1
      )
    }
  }

  private var rivalOpenSet: Set<Ideology> {
    if !opponentOptions.isEmpty {
      return Set(opponentOptions)
    }
    if let opponentAnchor {
      return Set(opponentAnchor.availableDialOptions)
    }
    return []
  }

  private var opponentAnchorSlot: SliceSlot? {
    guard let opponentAnchor else { return nil }
    return slots.first { $0.ideology == opponentAnchor }
  }

  public var body: some View {
    let radius = diameter * 0.5
    let hubDiameter = diameter * 0.24
    let isDarkDial = theme.pinwheel.isDarkDial

    let hasTopBadge =
      bonusBadge(for: .radical) != nil
      || bonusBadge(for: .reactionary) != nil
      || opponentAnchor == .radical
      || opponentAnchor == .reactionary
    let hasStackedTopBadge =
      (opponentAnchor == .radical && bonusBadge(for: .radical) != nil)
      || (opponentAnchor == .reactionary && bonusBadge(for: .reactionary) != nil)
    let hasBottomBadge = bonusBadge(for: .moderate) != nil || opponentAnchor == .moderate
    let hasStackedBottomBadge = opponentAnchor == .moderate && bonusBadge(for: .moderate) != nil

    let topPad: CGFloat = hasStackedTopBadge ? 34 : (hasTopBadge ? 26 : 18)
    let bottomPad: CGFloat = hasStackedBottomBadge ? 36 : (hasBottomBadge ? 26 : 16)
    let sidePad: CGFloat = diameter < 220 ? 34 : 38
    let centerYOffset = (topPad - bottomPad) * 0.5

    ZStack {
      // 1. Sole Outer Arc (Rival's 216° Prussian Indigo Window) + Engraved Brass Bezel + 5 Fixed Wedges + Rotating Brass Shutter
      ZStack {
        if let oppSlot = opponentAnchorSlot {
          RivalActiveArcShape(
            startAngle: .degrees(oppSlot.centerDegrees - 108.0),
            endAngle: .degrees(oppSlot.centerDegrees + 108.0)
          )
          .stroke(
            theme.palette.oppCobalt,
            style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
          )
          .frame(width: diameter + 19, height: diameter + 19)
          .shadow(color: theme.palette.oppCobalt.opacity(0.28), radius: 3)
          .allowsHitTesting(false)
        }

        // Burnished antique brass outer bezel with 40 engraved mechanical ticks
        Circle()
          .fill(
            AngularGradient(
              colors: [
                theme.palette.brassGoldDeep,
                theme.palette.brassGoldBright,
                theme.palette.brassGoldMid,
                theme.palette.brassGoldDeep,
                theme.palette.brassGoldBright,
                theme.palette.brassGoldMid,
                theme.palette.brassGoldDeep,
              ],
              center: .center
            )
          )
          .frame(width: diameter + 10, height: diameter + 10)
          .shadow(color: .black.opacity(isDarkDial ? 0.34 : 0.18), radius: 7, y: 3)

        Circle()
          .stroke(theme.pinwheel.outerRimStroke, lineWidth: 1.2)
          .frame(width: diameter + 10, height: diameter + 10)

        Canvas { ctx, size in
          let c = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
          let rOuter = (diameter + 9) * 0.5
          let rInner = (diameter + 1) * 0.5
          let tickInk = isDarkDial ? theme.pinwheel.hubOuterFill : theme.palette.inkPrimary
          for i in 0..<40 {
            let angle = (Double(i) * 9.0) * .pi / 180.0
            let isMajor = i.isMultiple(of: 8)
            var tick = Path()
            tick.move(
              to: CGPoint(
                x: c.x + cos(angle) * (isMajor ? rInner - 0.5 : rInner + 1),
                y: c.y + sin(angle) * (isMajor ? rInner - 0.5 : rInner + 1)
              )
            )
            tick.addLine(
              to: CGPoint(
                x: c.x + cos(angle) * rOuter,
                y: c.y + sin(angle) * rOuter
              )
            )
            ctx.stroke(
              tick,
              with: .color(tickInk.opacity(isMajor ? 0.65 : 0.32)),
              lineWidth: isMajor ? 1.4 : 0.8
            )
          }
        }
        .frame(width: diameter + 12, height: diameter + 12)
        .allowsHitTesting(false)

        // 5 Fixed Compass Wedges (clean bright ivory / royal twilight; zero rainbow fills)
        ForEach(slots) { slot in
          wedgeVisual(for: slot)
        }

        // Subtle archival newsprint grain across daylight pinwheel finishes
        if !isDarkDial, let grain = StageArtAsset.image(for: .cottonPaperGrain) {
          Image(uiImage: grain)
            .resizable(resizingMode: .tile)
            .opacity(max(0.14, theme.palette.paperGrainOpacity * 0.72))
            .clipShape(Circle())
            .frame(width: diameter, height: diameter)
            .allowsHitTesting(false)
        }

        // Rotating 144° recessed steel-engraved shutter hood covering [anchor + 108°, anchor + 252°]
        rotatingShutterHood(diameter: diameter, isDarkDial: isDarkDial)
          .rotationEffect(.degrees(shutterRotationDegrees))
          .allowsHitTesting(false)

        // Focused/locked-in crisp 2.4pt Gazette frame sits cleanly on top of spokes
        ForEach(slots) { slot in
          if slot.isActive && (focused == slot.ideology || lockedInPick == slot.ideology) {
            PinwheelWedgeShape(
              startAngle: .degrees(slot.centerDegrees - 36.0),
              endAngle: .degrees(slot.centerDegrees + 36.0)
            )
            .stroke(theme.pinwheel.focusedStroke, lineWidth: 2.4)
            .frame(width: diameter, height: diameter)
            .allowsHitTesting(false)
          }
        }

        Circle()
          .stroke(theme.pinwheel.outerRimStroke, lineWidth: 1.4)
          .frame(width: diameter, height: diameter)

        Circle()
          .inset(by: 3)
          .stroke(theme.pinwheel.innerFiligreeStroke, lineWidth: 0.75)
          .frame(width: diameter, height: diameter)
      }
      .frame(width: diameter, height: diameter)
      .contentShape(Circle())
      .onTapGesture { location in
        guard isEnabled else { return }
        handlePolarTap(at: location, radius: radius, hubRadius: hubDiameter * 0.5)
      }
      .offset(y: centerYOffset)

      // 2. Fixed-position wedge labels (non-hit-testing so bounds never bleed across spokes)
      ForEach(slots) { slot in
        wedgeLabelVisual(for: slot, radius: radius)
          .offset(y: centerYOffset)
          .allowsHitTesting(false)
      }

      // 3. Center brass spindle hub with rotating anchor pointer notch
      centerHub(diameter: hubDiameter)
        .offset(y: centerYOffset)
        .allowsHitTesting(false)
        .accessibilityHidden(true)

      // 4. Strictly-inscribed 44x44 polar-centroid buttons (zero cross-wedge overlap)
      ForEach(slots) { slot in
        wedgeCentroidButton(for: slot, radius: radius)
          .offset(y: centerYOffset)
      }

      // 5. Rival Anchor Diamond Placard (standalone when no bonus badge shares its fixed slice)
      if let oppSlot = opponentAnchorSlot, bonusBadge(for: oppSlot.ideology) == nil {
        rivalAnchorPointer(slot: oppSlot, radius: radius)
          .offset(y: centerYOffset)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }

      // 6. Gazette 2pt outer-rim bonus seals pinned at each fixed slice's polar angle
      ForEach(slots) { slot in
        if let badge = bonusBadge(for: slot.ideology) {
          let isSameSlotAsRival = opponentAnchorSlot?.ideology == slot.ideology
          outerRimBonusBadge(
            badge,
            slot: slot,
            radius: radius,
            includeRivalChip: isSameSlotAsRival
          )
          .offset(y: centerYOffset)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
        }
      }
    }
    .frame(width: diameter + sidePad * 2, height: diameter + topPad + bottomPad)
    .dynamicTypeSize(...DynamicTypeSize.large)
    .onChange(of: anchor) { _, newAnchor in
      let target = Self.fixedCompassDegrees(for: newAnchor)
      let delta = Self.shortestSignedDelta(from: shutterRotationDegrees, to: target)
      if reduceMotion {
        shutterRotationDegrees += delta
      } else {
        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
          shutterRotationDegrees += delta
        }
      }
    }
    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: focused)
  }

  // MARK: - Rotating 144° Recessed Steel-Engraved Shutter Hood

  private func rotatingShutterHood(diameter: CGFloat, isDarkDial: Bool) -> some View {
    let shutterShape = PinwheelWedgeShape(
      startAngle: .degrees(108.0),
      endAngle: .degrees(252.0)
    )
    return ZStack {
      shutterShape
        .fill(theme.pinwheel.shutterFill)

      Canvas { ctx, size in
        let step: CGFloat = 6.5
        var hatch1 = Path()
        var hatch2 = Path()
        var offset: CGFloat = -size.height
        while offset < size.width + size.height {
          hatch1.move(to: CGPoint(x: offset, y: 0))
          hatch1.addLine(to: CGPoint(x: offset + size.height, y: size.height))
          hatch2.move(to: CGPoint(x: offset + size.height, y: 0))
          hatch2.addLine(to: CGPoint(x: offset, y: size.height))
          offset += step
        }
        ctx.stroke(
          hatch1,
          with: .color(theme.pinwheel.shutterHatchInk.opacity(isDarkDial ? 0.24 : 0.17)),
          lineWidth: 0.95
        )
        ctx.stroke(
          hatch2,
          with: .color(theme.pinwheel.shutterHatchInk.opacity(isDarkDial ? 0.12 : 0.08)),
          lineWidth: 0.7
        )
      }
      .clipShape(shutterShape)

      // Brass bevel lip along the two radial edges framing the 216° open aperture
      Canvas { ctx, size in
        let c = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        let r = min(size.width, size.height) * 0.5
        for deg in [108.0, 252.0] {
          let rad = deg * .pi / 180.0
          var lip = Path()
          lip.move(to: c)
          lip.addLine(to: CGPoint(x: c.x + cos(rad) * r, y: c.y + sin(rad) * r))
          ctx.stroke(
            lip,
            with: .color(theme.palette.brassGoldDeep.opacity(0.85)),
            lineWidth: 3.2
          )
          ctx.stroke(
            lip,
            with: .color(theme.palette.brassGoldBright.opacity(0.95)),
            lineWidth: 1.4
          )
        }
      }
    }
    .frame(width: diameter, height: diameter)
    .shadow(color: .black.opacity(isDarkDial ? 0.36 : 0.16), radius: 3)
  }

  // MARK: - Rival Anchor Gazette Placard

  private var rivalAnchorChip: some View {
    HStack(spacing: 2.5) {
      Image(systemName: "diamond.fill")
        .font(.system(size: 7.0, weight: .bold))
      Text("RIVAL")
        .font(.system(size: 7.8, weight: .heavy))
        .tracking(0.5)
    }
    .foregroundStyle(theme.pinwheel.jewelInk)
    .padding(.horizontal, 6)
    .padding(.vertical, 2.5)
    .background(theme.palette.oppCobalt, in: RoundedRectangle(cornerRadius: 2))
    .overlay(
      RoundedRectangle(cornerRadius: 2).stroke(theme.pinwheel.jewelBorder, lineWidth: 1.4)
    )
    .shadow(color: .black.opacity(0.16), radius: 2.5, y: 1)
    .fixedSize()
  }

  private func rivalAnchorPointer(slot: SliceSlot, radius: CGFloat) -> some View {
    let pt = rimAnchorOffset(for: slot.ideology, radius: radius, isStacked: false)
    return
      rivalAnchorChip
      .offset(x: pt.x, y: pt.y)
  }

  // MARK: - Polar Hit Mapping (Works Across 0°/360° Seam & 6:00 Moderate)

  private func handlePolarTap(at location: CGPoint, radius: CGFloat, hubRadius: CGFloat) {
    let dx = location.x - radius
    let dy = location.y - radius
    let dist = hypot(dx, dy)
    guard dist >= hubRadius, dist <= radius else { return }

    let tapDeg = atan2(dy, dx) * 180.0 / .pi
    for slot in slots where slot.isActive {
      if Self.shortestAngularDistance(from: tapDeg, to: slot.centerDegrees) <= 36.0 {
        if focused == slot.ideology {
          onTapCast()
        } else {
          onTapSlice(slot.ideology)
        }
        return
      }
    }
  }

  // MARK: - Fixed Wedge Visual & Centroid Button

  private func wedgeVisual(for slot: SliceSlot) -> some View {
    let isFocused = focused == slot.ideology
    let isLockedIn = lockedInPick == slot.ideology
    let shape = PinwheelWedgeShape(
      startAngle: .degrees(slot.centerDegrees - 36.0),
      endAngle: .degrees(slot.centerDegrees + 36.0)
    )
    let fillColor: Color =
      if !slot.isActive {
        theme.pinwheel.shutterFill
      } else if isFocused || isLockedIn {
        theme.pinwheel.focusedWedgeFill
      } else {
        theme.pinwheel.activeWedgeFill
      }

    return
      shape
      .fill(fillColor)
      .overlay {
        shape.stroke(theme.pinwheel.spokeStroke, lineWidth: 1.1)
      }
      .frame(width: diameter, height: diameter)
  }

  private func labelPosition(for slot: SliceSlot, radius: CGFloat) -> CGPoint {
    let labelRadius: CGFloat =
      switch slot.ideology {
      case .moderate: radius * 0.60
      case .radical, .reactionary: radius * 0.625
      case .liberal, .conservative: radius * 0.635
      }
    let rad = slot.centerDegrees * .pi / 180.0
    return CGPoint(x: cos(rad) * labelRadius, y: sin(rad) * labelRadius)
  }

  private func wedgeLabelVisual(for slot: SliceSlot, radius: CGFloat) -> some View {
    let isFocused = focused == slot.ideology
    let isLockedIn = lockedInPick == slot.ideology
    let pos = labelPosition(for: slot, radius: radius)
    let winPts = Scoring.halfPointsForWin(
      pick: slot.ideology,
      base: playerBase,
      partyBase: playerPartyBase,
      rules: rules
    )
    let compactWin = HalfPointFormatter.formatCompactWin(winPts)
    let isRivalLocked = !rivalOpenSet.isEmpty && !rivalOpenSet.contains(slot.ideology)
    let uniformTitleSize: CGFloat =
      if diameter < 224 {
        8.6
      } else if diameter < 258 {
        9.6
      } else {
        10.8
      }
    let uniformMetaSize: CGFloat = diameter < 224 ? 9.8 : 10.6
    let isPersonalBonus = slot.ideology == playerBase
    let isPartyBonus = rules.useDualPartyScoring && slot.ideology == playerPartyBase

    return VStack(spacing: isFocused || isLockedIn ? 3 : 2) {
      if !slot.isActive {
        Image(systemName: "lock.fill")
          .font(.system(size: 9.5, weight: .bold))
          .foregroundStyle(theme.pinwheel.lockedTitleInk)
      }

      Text(slot.ideology.displayName.uppercased())
        .font(.system(size: uniformTitleSize, weight: .heavy))
        .tracking(-0.35)
        .foregroundStyle(
          !slot.isActive
            ? theme.pinwheel.lockedTitleInk
            : theme.pinwheel.activeTitleInk
        )
        .lineLimit(1)
        .minimumScaleFactor(0.72)
        .padding(.horizontal, 2)

      if isLockedIn {
        HStack(spacing: 3) {
          Image(systemName: "lock.fill")
            .font(.system(size: 8.0, weight: .bold))
          Text("LOCKED")
        }
        .font(theme.typography.jewelBadge)
        .foregroundStyle(theme.pinwheel.jewelInk)
        .lineLimit(1)
        .minimumScaleFactor(0.76)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(theme.pinwheel.jewelYouFill, in: RoundedRectangle(cornerRadius: 2))
      } else if isFocused {
        Text("CAST \(compactWin)")
          .font(.system(size: max(9.0, uniformMetaSize - 0.4), weight: .heavy, design: .serif))
          .tracking(0.3)
          .monospacedDigit()
          .foregroundStyle(theme.pinwheel.castPillInk)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
          .padding(.horizontal, 9)
          .padding(.vertical, 3.5)
          .background(theme.pinwheel.castPillBackground, in: RoundedRectangle(cornerRadius: 2))
          .overlay(
            RoundedRectangle(cornerRadius: 2)
              .stroke(theme.pinwheel.castPillInk.opacity(0.35), lineWidth: 0.75)
              .padding(1.5)
          )
      } else if let focused {
        if isRivalLocked {
          Text("Rival locked")
            .font(.system(size: max(8.2, uniformMetaSize - 1.2), weight: .semibold))
            .foregroundStyle(theme.pinwheel.lockedTitleInk)
            .lineLimit(1)
            .minimumScaleFactor(0.76)
        } else if focused.defeats(slot.ideology) {
          Text("✓ Wins")
            .font(.system(size: uniformMetaSize, weight: .bold))
            .foregroundStyle(theme.pinwheel.winInk)
            .lineLimit(1)
        } else {
          Text("✕ Loses")
            .font(.system(size: uniformMetaSize, weight: .bold))
            .foregroundStyle(theme.pinwheel.loseInk)
            .lineLimit(1)
        }
      } else if slot.isActive {
        HStack(spacing: 2) {
          if isPersonalBonus {
            Text("★")
              .foregroundStyle(theme.pinwheel.baseMetaInk)
          }
          if isPartyBonus {
            Text("⚑")
              .foregroundStyle(theme.pinwheel.partyMetaInk)
          }
          Text("Win \(compactWin)")
            .monospacedDigit()
            .foregroundStyle(
              !isEnabled
                ? theme.pinwheel.metaInk
                : (isPersonalBonus
                  ? theme.pinwheel.baseMetaInk
                  : (isPartyBonus ? theme.pinwheel.partyMetaInk : theme.pinwheel.metaInk))
            )
        }
        .font(.system(size: uniformMetaSize, weight: .bold))
        .lineLimit(1)
        .minimumScaleFactor(0.76)
      } else {
        Text("LOCKED")
          .font(.system(size: 8.2, weight: .bold))
          .tracking(0.4)
          .foregroundStyle(theme.pinwheel.lockedTitleInk)
          .lineLimit(1)
      }
    }
    .frame(width: radius * 0.72, height: max(46, radius * 0.44))
    .offset(x: pos.x, y: pos.y)
    .accessibilityHidden(true)
  }

  /// Strictly-inscribed 44×44 circular hit zone at each wedge's polar centroid.
  private func wedgeCentroidButton(for slot: SliceSlot, radius: CGFloat) -> some View {
    let isFocused = focused == slot.ideology
    let pos = labelPosition(for: slot, radius: radius)

    return Button {
      guard isEnabled, slot.isActive else { return }
      if isFocused {
        onTapCast()
      } else {
        onTapSlice(slot.ideology)
      }
    } label: {
      Color.clear
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .disabled(!isEnabled || !slot.isActive)
    .offset(x: pos.x, y: pos.y)
    .accessibilityIdentifier("pinwheel.slot.\(slot.slotName)")
    .accessibilityLabel(sliceAccessibilityLabel(for: slot, isFocused: isFocused))
    .accessibilityAddTraits(isFocused ? .isSelected : [])
  }

  // MARK: - Center Burnished Brass Spindle Hub + Rotating Anchor Pointer

  private func centerHub(diameter: CGFloat) -> some View {
    let transition = focused.flatMap { anchor.dialTransition(for: $0) }
    return ZStack {
      // Burnished brass anchor pointer notch pointing directly toward `anchorAngle`
      HubAnchorPointerShape()
        .fill(theme.palette.brassGoldBright)
        .overlay(
          HubAnchorPointerShape()
            .stroke(theme.palette.brassGoldDeep, lineWidth: 1.0)
        )
        .frame(width: diameter * 0.28, height: diameter * 0.26)
        .offset(x: diameter * 0.56)
        .rotationEffect(.degrees(shutterRotationDegrees))

      Circle()
        .fill(
          LinearGradient(
            colors: [
              theme.palette.brassGoldBright,
              theme.palette.brassGoldMid,
              theme.palette.brassGoldDeep,
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          )
        )
        .overlay(Circle().stroke(theme.pinwheel.hubOuterStroke, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.20), radius: 3, y: 1)

      Circle()
        .inset(by: 4.5)
        .fill(theme.pinwheel.hubInnerFill)
        .overlay(
          Circle()
            .inset(by: 4.5)
            .stroke(theme.pinwheel.hubInnerStroke, lineWidth: 1.3)
        )

      Group {
        switch transition?.direction {
        case .left:
          Image(systemName: "arrow.clockwise")
            .font(.system(size: diameter * 0.34, weight: .bold))
            .foregroundStyle(theme.pinwheel.hubIconInk)
        case .right:
          Image(systemName: "arrow.counterclockwise")
            .font(.system(size: diameter * 0.34, weight: .bold))
            .foregroundStyle(theme.pinwheel.hubIconInk)
        case .hold:
          Image(systemName: "scope")
            .font(.system(size: diameter * 0.32, weight: .bold))
            .foregroundStyle(theme.pinwheel.hubHoldInk)
        case nil:
          Image(systemName: "sparkle")
            .font(.system(size: diameter * 0.34, weight: .bold))
            .foregroundStyle(theme.pinwheel.hubSparkleInk)
        }
      }
    }
    .frame(width: diameter, height: diameter)
  }

  // MARK: - Gazette 2pt Outer-Rim Bonus Seals (Oxblood Personal ★, Brass Party ⚑, Prussian Rival)

  private enum BonusBadge {
    case youPersonal(String)
    case youParty(String)
    case youStacked(personalLabel: String, partyLabel: String)
    case oppOnly(String)
    case shared(youLabel: String, youIsPartyOnly: Bool, oppLabel: String)
  }

  private var personalWinText: String {
    HalfPointFormatter.formatCompactWin(
      rules.unalignedWinHalfPoints + rules.personalMatchBonusHalfPoints
    )
  }

  private var partyWinText: String {
    HalfPointFormatter.formatCompactWin(
      rules.unalignedWinHalfPoints + rules.partyMatchBonusHalfPoints
    )
  }

  private var stackedWinText: String {
    HalfPointFormatter.formatCompactWin(
      rules.unalignedWinHalfPoints + rules.personalMatchBonusHalfPoints
        + rules.partyMatchBonusHalfPoints
    )
  }

  private func bonusBadge(for ideology: Ideology) -> BonusBadge? {
    if !rules.useDualPartyScoring {
      let isYou = ideology == playerBase
      let isOpp = ideology == opponentBase
      if isYou && isOpp {
        return .shared(youLabel: "★ BOTH", youIsPartyOnly: false, oppLabel: "2×")
      }
      if isYou { return .youPersonal("YOU ★ 2×") }
      if isOpp { return .oppOnly("OPP ★ 2×") }
      return nil
    }

    let youPersonal = ideology == playerBase
    let youParty = playerPartyBase == ideology
    let oppPersonal = ideology == opponentBase
    let oppParty = opponentPartyBase == ideology

    let hasYou = youPersonal || youParty
    let oppTag: String? =
      switch (oppPersonal, oppParty) {
      case (true, true): "OPP ★⚑ \(stackedWinText)"
      case (true, false): "OPP ★ \(personalWinText)"
      case (false, true): "OPP ⚑ \(partyWinText)"
      case (false, false): nil
      }

    if hasYou, let oppTag {
      let compactYou: String =
        switch (youPersonal, youParty) {
        case (true, true): "YOU \(stackedWinText)"
        case (true, false): "★ \(personalWinText)"
        default: "⚑ \(partyWinText)"
        }
      let compactOpp: String =
        switch (oppPersonal, oppParty) {
        case (true, true): "OPP \(stackedWinText)"
        case (true, false): "★ \(personalWinText)"
        default: "⚑ \(partyWinText)"
        }
      _ = oppTag
      return .shared(
        youLabel: compactYou,
        youIsPartyOnly: !youPersonal && youParty,
        oppLabel: compactOpp
      )
    }

    if youPersonal && youParty {
      return .youStacked(personalLabel: "YOU ★", partyLabel: "⚑ \(stackedWinText)")
    }
    if youPersonal {
      return .youPersonal("YOU ★ \(personalWinText)")
    }
    if youParty {
      return .youParty("PARTY ⚑ \(partyWinText)")
    }
    if let oppTag {
      return .oppOnly(oppTag)
    }
    return nil
  }

  /// Fixed-compass outer-rim badge offsets tuned to stay strictly inside 375pt SE bounds
  /// while giving Moderate (6:00) clean safe-area clearance.
  private func rimAnchorOffset(
    for ideology: Ideology,
    radius: CGFloat,
    isStacked: Bool
  ) -> CGPoint {
    switch ideology {
    case .radical:
      return CGPoint(x: -(radius * 0.62), y: -(radius + (isStacked ? 16 : 11)))
    case .reactionary:
      return CGPoint(x: radius * 0.62, y: -(radius + (isStacked ? 16 : 11)))
    case .liberal:
      return CGPoint(x: -(radius + 6), y: radius * 0.36)
    case .conservative:
      return CGPoint(x: radius + 6, y: radius * 0.36)
    case .moderate:
      return CGPoint(x: 0, y: radius + (isStacked ? 18 : 13))
    }
  }

  private func outerRimBonusBadge(
    _ badge: BonusBadge,
    slot: SliceSlot,
    radius: CGFloat,
    includeRivalChip: Bool = false
  ) -> some View {
    let pt = rimAnchorOffset(for: slot.ideology, radius: radius, isStacked: includeRivalChip)
    let sealShape = RoundedRectangle(cornerRadius: 2)

    let badgeSeal = Group {
      switch badge {
      case .youPersonal(let label):
        Text(label)
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.pinwheel.jewelInk)
          .padding(.horizontal, 7)
          .padding(.vertical, 3)
          .background(theme.pinwheel.jewelYouFill, in: sealShape)
          .overlay(sealShape.stroke(theme.pinwheel.jewelBorder, lineWidth: 1.5))
          .shadow(color: .black.opacity(0.14), radius: 2.5, y: 1)

      case .youParty(let label):
        Text(label)
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.pinwheel.jewelInk)
          .padding(.horizontal, 7)
          .padding(.vertical, 3)
          .background(theme.pinwheel.jewelPartyFill, in: sealShape)
          .overlay(sealShape.stroke(theme.pinwheel.jewelBorder, lineWidth: 1.5))
          .shadow(color: .black.opacity(0.14), radius: 2.5, y: 1)

      case .youStacked(let personalLabel, let partyLabel):
        HStack(spacing: 0) {
          Text(personalLabel)
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.pinwheel.jewelInk)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(theme.pinwheel.jewelYouFill)
          Text(partyLabel)
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.pinwheel.jewelInk)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(theme.pinwheel.jewelPartyFill)
        }
        .clipShape(sealShape)
        .overlay(sealShape.stroke(theme.pinwheel.jewelBorder, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.14), radius: 2.5, y: 1)

      case .oppOnly(let label):
        Text(label)
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.pinwheel.jewelInk)
          .padding(.horizontal, 7)
          .padding(.vertical, 3)
          .background(theme.pinwheel.jewelOppFill, in: sealShape)
          .overlay(sealShape.stroke(theme.pinwheel.jewelBorder, lineWidth: 1.5))
          .shadow(color: .black.opacity(0.14), radius: 2.5, y: 1)

      case .shared(let youLabel, let youIsPartyOnly, let oppLabel):
        HStack(spacing: 0) {
          Text(youLabel)
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.pinwheel.jewelInk)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
              youIsPartyOnly ? theme.pinwheel.jewelPartyFill : theme.pinwheel.jewelYouFill
            )
          Text(oppLabel)
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.pinwheel.jewelInk)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(theme.pinwheel.jewelOppFill)
        }
        .clipShape(sealShape)
        .overlay(sealShape.stroke(theme.pinwheel.jewelBorder, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.14), radius: 2.5, y: 1)
      }
    }
    .lineLimit(1)
    .fixedSize()

    return VStack(spacing: 2) {
      if slot.ideology == .moderate {
        if includeRivalChip {
          rivalAnchorChip
        }
        badgeSeal
      } else {
        badgeSeal
        if includeRivalChip {
          rivalAnchorChip
        }
      }
    }
    .fixedSize()
    .offset(x: pt.x, y: pt.y)
  }

  private func sliceAccessibilityLabel(for slot: SliceSlot, isFocused: Bool) -> String {
    let winPts = Scoring.halfPointsForWin(
      pick: slot.ideology,
      base: playerBase,
      partyBase: playerPartyBase,
      rules: rules
    )
    let compactWin = HalfPointFormatter.formatCompactWin(winPts)
    let hasRivalWheel = !rivalOpenSet.isEmpty
    let isRivalLocked = hasRivalWheel && !rivalOpenSet.contains(slot.ideology)
    var parts = [slot.ideology.displayName]

    if rules.useDualPartyScoring {
      if slot.ideology == playerBase && slot.ideology == playerPartyBase {
        parts.append("your personal and party base, win \(stackedWinText)")
      } else if slot.ideology == playerBase {
        parts.append("your personal base, win \(personalWinText)")
      } else if slot.ideology == playerPartyBase {
        parts.append("your party base, win \(partyWinText)")
      }
      if slot.ideology == opponentBase && slot.ideology == opponentPartyBase {
        parts.append("rival personal and party base")
      } else if slot.ideology == opponentBase {
        parts.append("rival personal base")
      } else if slot.ideology == opponentPartyBase {
        parts.append("rival party base")
      }
    } else {
      if slot.ideology == playerBase { parts.append("your 2x base") }
      if slot.ideology == opponentBase { parts.append("opponent 2x base") }
    }

    if let opponentAnchor, slot.ideology == opponentAnchor {
      parts.append("rival center anchor")
    }

    if hasRivalWheel {
      parts.append(isRivalLocked ? "locked on rival's wheel" : "open on rival's wheel")
    }

    if !slot.isActive {
      parts.append("locked this turn")
      if let focused {
        let matchup =
          focused.defeats(slot.ideology)
          ? "your focused pick wins against this"
          : "your focused pick loses to this"
        parts.append(matchup)
      }
    } else if isFocused {
      parts.append("focused, win \(compactWin), tap again to cast")
    } else if let focused {
      let matchup =
        focused.defeats(slot.ideology)
        ? "your focused pick wins against this"
        : "your focused pick loses to this"
      parts.append("\(matchup), tap to preview \(slot.ideology.displayName)")
    } else {
      parts.append("available, win \(compactWin), tap to preview")
    }
    return parts.joined(separator: ", ")
  }
}

/// Pie-slice shape centered in its frame.
nonisolated struct PinwheelWedgeShape: Shape {
  let startAngle: Angle
  let endAngle: Angle

  func path(in rect: CGRect) -> Path {
    let center = CGPoint(x: rect.midX, y: rect.midY)
    let radius = min(rect.width, rect.height) * 0.5
    var path = Path()
    path.move(to: center)
    path.addArc(
      center: center,
      radius: radius,
      startAngle: startAngle,
      endAngle: endAngle,
      clockwise: false
    )
    path.closeSubpath()
    return path
  }
}

/// 216° Prussian Indigo arc spanning the rival's 3 playable slices.
nonisolated struct RivalActiveArcShape: Shape {
  let startAngle: Angle
  let endAngle: Angle

  func path(in rect: CGRect) -> Path {
    let center = CGPoint(x: rect.midX, y: rect.midY)
    let radius = min(rect.width, rect.height) * 0.5
    var path = Path()
    path.addArc(
      center: center,
      radius: radius,
      startAngle: startAngle,
      endAngle: endAngle,
      clockwise: false
    )
    return path
  }
}

/// Small right-pointing triangular brass pointer notch attached to the center hub perimeter.
nonisolated struct HubAnchorPointerShape: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: rect.maxX, y: rect.midY))
    path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
    path.closeSubpath()
    return path
  }
}
