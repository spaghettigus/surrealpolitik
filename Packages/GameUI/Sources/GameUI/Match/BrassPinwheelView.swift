import GameCore
import SwiftUI

/// Look-first presentation option for rival wheel clarity and dual personal/party bonus markers.
/// Option A (`outerArc`) is the Release default; `dualTrack` is switchable in `#if DEBUG`.
public nonisolated enum RivalWheelStyle: String, CaseIterable, Hashable, Sendable {
  /// Option A: Clean 216° cobalt outer arc + anchor diamond outside the brass bezel + outer-rim bonus pills.
  case outerArc
  /// Option B: Cobalt inner-edge wedge rim highlight + inline ★/⚑ micro-badges + compact rival summary strip.
  case dualTrack
}

/// Production 5-Wedge Brass Pinwheel with 40-tick engraved brass bezel, 5-shade lithograph ideology
/// washes, mechanical shutter-plate locked hatching, rival 216° cobalt arc, and v5 dual personal/party markers.
/// - Top 3 slices (10:00, 12:00 anchor, 2:00) are active in distinct lithograph washes (daylight or nocturnal).
/// - Bottom 2 slices (4:30, 7:30) are locked with subtle mechanical cross-hatching and lock icon.
/// - Asymmetric framing hugs the non-clickable bottom arc tightly above the bottom safe area.
/// - Uses exact 44x44 polar centroid buttons (for crisp VoiceOver & UI-test geometry) PLUS full-wedge
///   polar hit testing so tapping anywhere inside an active wedge responds immediately.
public struct BrassPinwheelView: View {
  public let anchor: Ideology
  public let playerBase: Ideology
  public let opponentBase: Ideology
  public let opponentAnchor: Ideology?
  public let opponentOptions: [Ideology]
  public let playerPartyBase: Ideology?
  public let opponentPartyBase: Ideology?
  public let wheelStyle: RivalWheelStyle
  public let focused: Ideology?
  public let lockedInPick: Ideology?
  public let rules: RuleSet
  public let diameter: CGFloat
  public let isEnabled: Bool
  public let onTapSlice: (Ideology) -> Void
  public let onTapCast: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(
    anchor: Ideology,
    playerBase: Ideology,
    opponentBase: Ideology,
    opponentAnchor: Ideology? = nil,
    opponentOptions: [Ideology] = [],
    playerPartyBase: Ideology? = nil,
    opponentPartyBase: Ideology? = nil,
    wheelStyle: RivalWheelStyle = .outerArc,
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
    self.wheelStyle = wheelStyle
    self.focused = focused
    self.lockedInPick = lockedInPick
    self.rules = rules
    self.diameter = diameter
    self.isEnabled = isEnabled
    self.onTapSlice = onTapSlice
    self.onTapCast = onTapCast
  }

  /// Fixed 5-slot polar order relative to `anchor` at 12:00 (-90°).
  private struct SliceSlot: Identifiable {
    let offset: Int
    let slotName: String
    let ideology: Ideology
    let centerDegrees: Double
    let isActive: Bool
    var id: Int { offset }
  }

  private var slots: [SliceSlot] {
    [
      SliceSlot(
        offset: 0, slotName: "center", ideology: anchor, centerDegrees: -90, isActive: true),
      SliceSlot(
        offset: 1, slotName: "right", ideology: anchor.shifted(by: 1), centerDegrees: -18,
        isActive: true),
      SliceSlot(
        offset: 2, slotName: "lockedRight", ideology: anchor.shifted(by: 2), centerDegrees: 54,
        isActive: false),
      SliceSlot(
        offset: -2, slotName: "lockedLeft", ideology: anchor.shifted(by: -2), centerDegrees: 126,
        isActive: false),
      SliceSlot(
        offset: -1, slotName: "left", ideology: anchor.shifted(by: -1), centerDegrees: 198,
        isActive: true),
    ]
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
    let hasStackedTopBadge =
      opponentAnchorSlot?.offset == 0 && bonusBadge(for: anchor) != nil
    let topPad: CGFloat = hasStackedTopBadge ? 34 : 26
    let bottomPad: CGFloat = diameter < 220 ? 14 : 12
    let sidePad: CGFloat = 28
    let centerYOffset = (topPad - bottomPad) * 0.5

    VStack(spacing: 3) {
      if wheelStyle == .dualTrack, let oppAnchor = opponentAnchor {
        rivalSummaryStrip(oppAnchor: oppAnchor)
      }

      ZStack {
        // 1. Heirloom 1920s Brass Bezel + 5-Wedge Lithograph Disc + Rival Cobalt Outer Arc
        ZStack {
          // 216° Rival Cobalt Active Arc cleanly outside the brass bezel (crisp solid stroke in both styles)
          if let oppSlot = opponentAnchorSlot {
            RivalActiveArcShape(
              startAngle: .degrees(oppSlot.centerDegrees - 108.0),
              endAngle: .degrees(oppSlot.centerDegrees + 108.0)
            )
            .stroke(
              theme.palette.oppCobalt,
              style: StrokeStyle(
                lineWidth: wheelStyle == .dualTrack ? 4.0 : 4.5,
                lineCap: .round
              )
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

          ForEach(slots) { slot in
            wedgeVisual(for: slot, isDarkDial: isDarkDial)
          }

          // Option B (`dualTrack`): Subtle solid cobalt inner-rim tick along the rival's 3 active wedges
          if wheelStyle == .dualTrack, let oppSlot = opponentAnchorSlot {
            RivalActiveArcShape(
              startAngle: .degrees(oppSlot.centerDegrees - 106.0),
              endAngle: .degrees(oppSlot.centerDegrees + 106.0)
            )
            .stroke(
              theme.palette.oppCobalt.opacity(0.85),
              style: StrokeStyle(lineWidth: 1.8, lineCap: .round)
            )
            .frame(width: diameter - 6, height: diameter - 6)
            .allowsHitTesting(false)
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

          Circle()
            .stroke(theme.pinwheel.outerRimStroke, lineWidth: 1.4)
            .frame(width: diameter, height: diameter)

          Circle()
            .inset(by: 3)
            .stroke(theme.pinwheel.innerFiligreeStroke, lineWidth: 0.75)
            .frame(width: diameter, height: diameter)

          ActiveTopArcShape()
            .stroke(
              isEnabled
                ? theme.pinwheel.activeArcStroke
                : theme.pinwheel.lockedTitleInk.opacity(0.60),
              style: StrokeStyle(lineWidth: 3.6, lineCap: .round)
            )
            .frame(width: diameter + 2, height: diameter + 2)
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .onTapGesture { location in
          guard isEnabled else { return }
          handlePolarTap(at: location, radius: radius, hubRadius: hubDiameter * 0.5)
        }
        .offset(y: centerYOffset)

        // 2. Visual wedge labels (strictly non-hit-testing so label bounds never bleed across spokes!)
        ForEach(slots) { slot in
          wedgeLabelVisual(for: slot, radius: radius)
            .offset(y: centerYOffset)
            .allowsHitTesting(false)
        }

        // 3. Center brass rotation spindle hub (decorative; hidden from VoiceOver)
        centerHub(diameter: hubDiameter)
          .offset(y: centerYOffset)
          .allowsHitTesting(false)
          .accessibilityHidden(true)

        // 4. Compact strictly-inscribed 44x44 polar-centroid buttons (zero cross-wedge overlap!)
        ForEach(slots) { slot in
          wedgeCentroidButton(for: slot, radius: radius)
            .offset(y: centerYOffset)
        }

        // 5. Rival Anchor Diamond Pointer pinned dead-center on oppSlot.centerDegrees
        //    (when a bonus jewel sits on the same slot, they stack cleanly together in step 6)
        if let oppSlot = opponentAnchorSlot, bonusBadge(for: oppSlot.ideology) == nil {
          rivalAnchorPointer(slot: oppSlot, radius: radius)
            .offset(y: centerYOffset)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }

        // 6. Upright outer-rim bonus jewels tucked cleanly along outer arcs
        ForEach(slots) { slot in
          if let badge = bonusBadge(for: slot.ideology) {
            let isSameSlotAsRival = opponentAnchorSlot?.offset == slot.offset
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
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
    .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82), value: anchor)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: focused)
  }

  // MARK: - Option B Rival Summary Strip

  private func rivalSummaryStrip(oppAnchor: Ideology) -> some View {
    let openList =
      opponentOptions.isEmpty
      ? oppAnchor.availableDialOptions
      : opponentOptions
    let openText = openList.map(\.shortAbbreviation).joined(separator: ", ")

    return HStack(spacing: 4) {
      Image(systemName: "diamond.fill")
        .font(.system(size: 7.0, weight: .bold))
        .foregroundStyle(theme.palette.oppCobalt)

      Text("Rival on \(oppAnchor.displayName) · Can play \(openText)")
        .font(.system(size: 9.5, weight: .semibold))
        .foregroundStyle(theme.palette.inkPrimary)
        .lineLimit(1)
        .minimumScaleFactor(0.76)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 2.5)
    .background(theme.palette.oppCobaltSurface, in: Capsule())
    .overlay(Capsule().stroke(theme.palette.oppCobalt.opacity(0.55), lineWidth: 1))
    .accessibilityIdentifier("pinwheel.rivalSummaryStrip")
  }

  // MARK: - Rival Anchor Diamond Pointer

  private var rivalAnchorChip: some View {
    HStack(spacing: 2.5) {
      Image(systemName: "diamond.fill")
        .font(.system(size: 7.5, weight: .bold))
      Text("RIVAL")
        .font(.system(size: 8, weight: .heavy))
        .tracking(0.4)
    }
    .foregroundStyle(theme.pinwheel.jewelInk)
    .padding(.horizontal, 6)
    .padding(.vertical, 2.5)
    .background(theme.palette.oppCobalt, in: Capsule())
    .overlay(Capsule().stroke(theme.pinwheel.jewelBorder, lineWidth: 1.5))
    .shadow(color: .black.opacity(0.16), radius: 3, y: 1)
    .fixedSize()
  }

  private func rivalAnchorPointer(slot: SliceSlot, radius: CGFloat) -> some View {
    let rad = slot.centerDegrees * .pi / 180.0
    let pointerRadius = radius + 12.5
    let x = cos(rad) * pointerRadius
    let y = sin(rad) * pointerRadius

    return
      rivalAnchorChip
      .offset(x: x, y: y)
  }

  // MARK: - Polar Hit Mapping

  private func handlePolarTap(at location: CGPoint, radius: CGFloat, hubRadius: CGFloat) {
    let dx = location.x - radius
    let dy = location.y - radius
    let dist = hypot(dx, dy)
    guard dist >= hubRadius, dist <= radius else { return }

    var deg = atan2(dy, dx) * 180.0 / .pi  // -180..180
    if deg < -126 { deg += 360 }  // wrap into [-126, 234)

    for slot in slots where slot.isActive {
      let start = slot.centerDegrees - 36.0
      let end = slot.centerDegrees + 36.0
      if deg >= start && deg < end {
        onTapSlice(slot.ideology)
        return
      }
    }
  }

  // MARK: - Wedge Visual & Centroid Button

  private func wedgeVisual(for slot: SliceSlot, isDarkDial: Bool) -> some View {
    let isFocused = focused == slot.ideology
    let isLockedIn = lockedInPick == slot.ideology
    let isInactiveWheel = !isEnabled && !isLockedIn
    let shape = PinwheelWedgeShape(
      startAngle: .degrees(slot.centerDegrees - 36.0),
      endAngle: .degrees(slot.centerDegrees + 36.0)
    )
    let tintState: SurrealpolitikTheme.Palette.PinwheelSliceTintState =
      if !slot.isActive {
        .locked
      } else if isFocused || isLockedIn {
        .focused
      } else if isInactiveWheel {
        .inactive
      } else {
        .active
      }

    let fillColor = theme.palette.ideologySliceFill(
      for: slot.ideology,
      state: tintState,
      isDarkDial: isDarkDial
    )
    let accentStroke = theme.palette.ideologySliceAccent(
      for: slot.ideology,
      isDarkDial: isDarkDial
    )

    return
      shape
      .fill(fillColor)
      .overlay {
        if !slot.isActive {
          Canvas { ctx, size in
            let step: CGFloat = 7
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
            let hatchInk = isDarkDial ? theme.pinwheel.outerRimStroke : theme.palette.inkPrimary
            ctx.stroke(
              hatch1,
              with: .color(hatchInk.opacity(isDarkDial ? 0.14 : 0.075)),
              lineWidth: 0.85
            )
            ctx.stroke(
              hatch2,
              with: .color(hatchInk.opacity(isDarkDial ? 0.07 : 0.035)),
              lineWidth: 0.65
            )
          }
          .clipShape(shape)
          .allowsHitTesting(false)
        } else if isFocused || isLockedIn {
          shape
            .stroke(accentStroke, lineWidth: 3.6)
            .clipShape(shape)
        }
      }
      .overlay {
        shape.stroke(
          isFocused || isLockedIn
            ? theme.pinwheel.focusedStroke
            : theme.pinwheel.spokeStroke,
          lineWidth: isFocused || isLockedIn ? 2.0 : 1.1
        )
      }
      .frame(width: diameter, height: diameter)
  }

  private func labelPosition(for slot: SliceSlot, radius: CGFloat) -> CGPoint {
    let labelRadius = radius * (slot.isActive ? (slot.offset == 0 ? 0.60 : 0.635) : 0.59)
    let labelDegrees: Double =
      switch slot.offset {
      case -2: slot.centerDegrees + 5.0
      case 2: slot.centerDegrees - 5.0
      default: slot.centerDegrees
      }
    let rad = labelDegrees * .pi / 180.0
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
      if diameter < 236 {
        8.9
      } else if diameter < 268 {
        10.0
      } else {
        11.2
      }
    let uniformMetaSize: CGFloat = diameter < 236 ? 10.2 : 11.0
    let inlineBonusGlyphs: String = {
      guard wheelStyle == .dualTrack, rules.useDualPartyScoring else { return "" }
      var glyphs = ""
      if slot.ideology == playerBase { glyphs += "★" }
      if let playerPartyBase, slot.ideology == playerPartyBase { glyphs += "⚑" }
      return glyphs.isEmpty ? "" : "\(glyphs) "
    }()

    return VStack(spacing: isFocused || isLockedIn ? 3.5 : 2.5) {
      if !slot.isActive {
        Image(systemName: "lock.fill")
          .font(.system(size: 10, weight: .bold))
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
            .font(.system(size: 8.5, weight: .bold))
          Text("LOCKED")
        }
        .font(theme.typography.jewelBadge)
        .foregroundStyle(theme.pinwheel.jewelInk)
        .lineLimit(1)
        .minimumScaleFactor(0.76)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(theme.pinwheel.jewelYouFill, in: Capsule())
      } else if isFocused {
        Text("CAST \(compactWin)")
          .font(theme.typography.jewelBadge)
          .monospacedDigit()
          .foregroundStyle(theme.pinwheel.castPillInk)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
          .padding(.horizontal, 10)
          .padding(.vertical, 4.5)
          .background(theme.pinwheel.castPillBackground, in: Capsule())
      } else if let focused {
        if isRivalLocked {
          Text("Rival locked")
            .font(.system(size: max(8.5, uniformMetaSize - 1.2), weight: .semibold))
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
        let isHighlightedBonus =
          slot.ideology == playerBase
          || (rules.useDualPartyScoring && slot.ideology == playerPartyBase)
        Text("\(inlineBonusGlyphs)Win \(compactWin)")
          .font(.system(size: uniformMetaSize, weight: .semibold))
          .monospacedDigit()
          .foregroundStyle(
            !isEnabled
              ? theme.pinwheel.metaInk
              : (isHighlightedBonus
                ? theme.pinwheel.baseMetaInk
                : theme.pinwheel.metaInk)
          )
          .lineLimit(1)
          .minimumScaleFactor(0.76)
      } else {
        Text("LOCKED")
          .font(.system(size: 8.5, weight: .bold))
          .tracking(0.4)
          .foregroundStyle(theme.pinwheel.lockedTitleInk)
          .lineLimit(1)
      }
    }
    .frame(width: radius * 0.72, height: max(48, radius * 0.44))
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

  // MARK: - Center Burnished Brass Spindle Hub (Strictly Non-Button)

  private func centerHub(diameter: CGFloat) -> some View {
    let transition = focused.flatMap { anchor.dialTransition(for: $0) }
    return ZStack {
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

  // MARK: - Upright Outer-Rim Bonus Jewels (Dual v5 ★/⚑ + Legacy v3/v4 2×)

  private enum BonusBadge {
    case youOnly(String)
    case oppOnly(String)
    case shared(youLabel: String, oppLabel: String)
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
      if isYou && isOpp { return .shared(youLabel: "★ BOTH", oppLabel: "2×") }
      if isYou { return .youOnly("★ YOU 2×") }
      if isOpp { return .oppOnly("★ OPP 2×") }
      return nil
    }

    let youPersonal = ideology == playerBase
    let youParty = playerPartyBase == ideology
    let oppPersonal = ideology == opponentBase
    let oppParty = opponentPartyBase == ideology

    let youTag: String? =
      switch (youPersonal, youParty) {
      case (true, true): "YOU ★⚑ \(stackedWinText)"
      case (true, false): "YOU ★ \(personalWinText)"
      case (false, true): "PARTY ⚑ \(partyWinText)"
      case (false, false): nil
      }

    let oppTag: String? =
      switch (oppPersonal, oppParty) {
      case (true, true): "OPP ★⚑ \(stackedWinText)"
      case (true, false): "OPP ★ \(personalWinText)"
      case (false, true): "OPP ⚑ \(partyWinText)"
      case (false, false): nil
      }

    switch (youTag, oppTag) {
    case (let y?, let o?):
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
      _ = (y, o)
      return .shared(youLabel: compactYou, oppLabel: compactOpp)
    case (let y?, nil):
      return .youOnly(y)
    case (nil, let o?):
      return .oppOnly(o)
    case (nil, nil):
      return nil
    }
  }

  private func outerRimBonusBadge(
    _ badge: BonusBadge,
    slot: SliceSlot,
    radius: CGFloat,
    includeRivalChip: Bool = false
  ) -> some View {
    let x: CGFloat
    let y: CGFloat
    switch slot.offset {
    case 0:
      x = 0
      y = -(radius + (includeRivalChip ? 18 : 12))
    case -1:
      x = -(radius + 7)
      y = -(radius * 0.56)
    case 1:
      x = radius + 7
      y = -(radius * 0.56)
    case -2:
      x = -(radius * 1.05)
      y = radius * 0.62
    default:
      x = radius * 1.05
      y = radius * 0.62
    }

    let badgePill = Group {
      switch badge {
      case .youOnly(let label):
        Text(label)
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.pinwheel.jewelInk)
          .padding(.horizontal, 8)
          .padding(.vertical, 3.5)
          .background(theme.pinwheel.jewelYouFill, in: Capsule())
          .overlay(Capsule().stroke(theme.pinwheel.jewelBorder, lineWidth: 2))
          .shadow(color: .black.opacity(0.12), radius: 3, y: 1)

      case .oppOnly(let label):
        Text(label)
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.pinwheel.jewelInk)
          .padding(.horizontal, 8)
          .padding(.vertical, 3.5)
          .background(theme.pinwheel.jewelOppFill, in: Capsule())
          .overlay(Capsule().stroke(theme.pinwheel.jewelBorder, lineWidth: 2))
          .shadow(color: .black.opacity(0.12), radius: 3, y: 1)

      case .shared(let youLabel, let oppLabel):
        HStack(spacing: 0) {
          Text(youLabel)
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.pinwheel.jewelInk)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 3.5)
            .background(theme.pinwheel.jewelYouFill)
          Text(oppLabel)
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.pinwheel.jewelInk)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 3.5)
            .background(theme.pinwheel.jewelOppFill)
        }
        .clipShape(Capsule())
        .overlay(Capsule().stroke(theme.pinwheel.jewelBorder, lineWidth: 2))
        .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
      }
    }
    .lineLimit(1)
    .fixedSize()

    return VStack(spacing: 2) {
      badgePill
      if includeRivalChip {
        rivalAnchorChip
      }
    }
    .fixedSize()
    .offset(x: x, y: y)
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

/// Brass outer-rim highlight arc spanning the top 3 active slices (162°..378°).
nonisolated struct ActiveTopArcShape: Shape {
  func path(in rect: CGRect) -> Path {
    let center = CGPoint(x: rect.midX, y: rect.midY)
    let radius = min(rect.width, rect.height) * 0.5
    var path = Path()
    path.addArc(
      center: center,
      radius: radius,
      startAngle: .degrees(162),
      endAngle: .degrees(378),
      clockwise: false
    )
    return path
  }
}

/// 216° cobalt arc spanning the rival's 3 playable slices.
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
