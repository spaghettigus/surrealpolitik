import GameCore
import SwiftUI

/// Production Option 1 Clean 5-Wedge Brass Pinwheel.
/// - Top 3 slices (10:00, 12:00 anchor, 2:00) are active in luminous warm ivory.
/// - Bottom 2 slices (4:30, 7:30) are locked in flat matte stone with a small lock icon.
/// - Upright outer-rim jewels mark `★ YOU 2×` (Gold), `★ OPP 2×` (Cobalt), or split `★ BOTH 2×`.
/// - Neutral Idle displays `Win +2` / `Win +1`; focusing an active wedge turns it Gold with the
///   sole solid `CAST +N` button and shows crisp Emerald `✓ Win` / Crimson `✕ Lose` across the
///   other 4 wedges (zero pill soup!).
/// - Uses exact polar centroid buttons (for crisp VoiceOver & UI-test geometry) PLUS full-wedge
///   polar hit testing so tapping anywhere inside a wedge responds immediately.
public struct BrassPinwheelView: View {
  public let anchor: Ideology
  public let playerBase: Ideology
  public let opponentBase: Ideology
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

  public var body: some View {
    let radius = diameter * 0.5
    let hubDiameter = diameter * 0.24
    let rimPad: CGFloat = 34

    ZStack {
      // 1. Visual 5-wedge disc with newspaper lithograph tints, engraved hatching, and exact polar tap detection
      ZStack {
        ForEach(slots) { slot in
          wedgeVisual(for: slot)
        }

        // Subtle archival newsprint grain across the entire pinwheel disc
        if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
          Image(uiImage: grain)
            .resizable(resizingMode: .tile)
            .opacity(theme.palette.paperGrainOpacity * 0.65)
            .clipShape(Circle())
            .allowsHitTesting(false)
        }

        Circle()
          .stroke(theme.palette.inkSecondary.opacity(0.62), lineWidth: 1.3)
          .frame(width: diameter, height: diameter)

        Circle()
          .inset(by: 3)
          .stroke(theme.palette.doubleRule.opacity(0.80), lineWidth: 0.8)
          .frame(width: diameter, height: diameter)

        ActiveTopArcShape()
          .stroke(
            isEnabled ? theme.palette.inkPrimary : theme.palette.inkMuted.opacity(0.5),
            style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
          )
          .frame(width: diameter + 2, height: diameter + 2)
      }
      .frame(width: diameter, height: diameter)
      .contentShape(Circle())
      .onTapGesture { location in
        guard isEnabled else { return }
        handlePolarTap(at: location, radius: radius, hubRadius: hubDiameter * 0.5)
      }

      // 2. Visual wedge labels (strictly non-hit-testing so label bounds never bleed across spokes!)
      ForEach(slots) { slot in
        wedgeLabelVisual(for: slot, radius: radius)
          .allowsHitTesting(false)
      }

      // 3. Center non-button brass rotation spindle hub (decorative; hidden from VoiceOver)
      centerHub(diameter: hubDiameter)
        .allowsHitTesting(false)
        .accessibilityHidden(true)

      // 4. Compact strictly-inscribed 44x44 polar-centroid buttons (zero cross-wedge overlap!)
      //    All touches outside the inscribed 44pt circle fall through to exact polar handlePolarTap.
      ForEach(slots) { slot in
        wedgeCentroidButton(for: slot, radius: radius)
      }

      // 5. Upright outer-rim 2× jewels strictly outside the disc rim (decorative; announced by slice labels)
      ForEach(slots) { slot in
        if let jewel = jewelKind(for: slot.ideology) {
          outerRimJewel(kind: jewel, atDegrees: slot.centerDegrees, radius: radius)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
    }
    .frame(width: diameter + rimPad * 2, height: diameter + rimPad * 2)
    .dynamicTypeSize(...DynamicTypeSize.large)
    .animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.82), value: anchor)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: focused)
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

  private func wedgeVisual(for slot: SliceSlot) -> some View {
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

    let fillColor = theme.palette.ideologySliceFill(for: slot.ideology, state: tintState)
    let accentStroke = theme.palette.ideologySliceAccent(for: slot.ideology)

    return
      shape
      .fill(fillColor)
      .overlay {
        if !slot.isActive {
          // 1920s engraved newspaper diagonal hatching clearly marks mechanically locked wedges
          Canvas { ctx, size in
            let step: CGFloat = 7
            var path = Path()
            var offset: CGFloat = -size.height
            while offset < size.width + size.height {
              path.move(to: CGPoint(x: offset, y: 0))
              path.addLine(to: CGPoint(x: offset + size.height, y: size.height))
              offset += step
            }
            ctx.stroke(path, with: .color(theme.palette.inkPrimary.opacity(0.10)), lineWidth: 0.9)
          }
          .clipShape(shape)
          .allowsHitTesting(false)
        } else if isFocused || isLockedIn {
          // Subtle warm editorial inner spotlight highlight on the selected/locked wedge
          shape
            .stroke(accentStroke, lineWidth: 2.6)
            .clipShape(shape)
        }
      }
      .overlay {
        shape.stroke(
          isFocused || isLockedIn
            ? accentStroke
            : (slot.isActive
              ? theme.palette.inkSecondary.opacity(0.55)
              : theme.palette.inkMuted.opacity(0.45)),
          lineWidth: isFocused || isLockedIn ? 2.2 : 1.1
        )
      }
      .frame(width: diameter, height: diameter)
  }

  private func labelPosition(for slot: SliceSlot, radius: CGFloat) -> CGPoint {
    // Active side wedges push slightly outward into the wider pie arc so long labels (REACTIONARY)
    // stay well clear of spoke dividers even when focused with the CAST pill below them.
    let labelRadius = radius * (slot.isActive ? (slot.offset == 0 ? 0.60 : 0.635) : 0.59)
    // Nudge bottom locked labels slightly outward from the vertical center spoke so CONSERVATIVE stays well clear.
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
    let isDimmedInactive = !slot.isActive || (!isEnabled && !isLockedIn)
    let pos = labelPosition(for: slot, radius: radius)
    let winPts = Scoring.halfPointsForWin(pick: slot.ideology, base: playerBase, rules: rules)
    let compactWin = HalfPointFormatter.formatCompactWin(winPts)
    let uniformTitleSize: CGFloat =
      if diameter < 236 {
        9.2
      } else if diameter < 268 {
        10.2
      } else {
        11.2
      }
    let uniformMetaSize: CGFloat = diameter < 236 ? 10.5 : 11.2

    return VStack(spacing: isFocused || isLockedIn ? 3.5 : 2.5) {
      if !slot.isActive {
        Image(systemName: "lock.fill")
          .font(.system(size: 10, weight: .bold))
          .foregroundStyle(theme.palette.inkSecondary.opacity(0.75))
      }

      Text(slot.ideology.displayName.uppercased())
        .font(.system(size: uniformTitleSize, weight: .heavy))
        .tracking(-0.35)
        .foregroundStyle(
          isDimmedInactive
            ? theme.palette.inkSecondary.opacity(0.68)
            : theme.palette.inkPrimary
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
        .foregroundStyle(theme.palette.inkOnDark)
        .lineLimit(1)
        .minimumScaleFactor(0.76)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(theme.palette.youGold, in: Capsule())
      } else if isFocused {
        Text("CAST \(compactWin)")
          .font(theme.typography.jewelBadge)
          .monospacedDigit()
          .foregroundStyle(theme.palette.inkOnDark)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
          .padding(.horizontal, 10)
          .padding(.vertical, 4.5)
          .background(theme.palette.hudEspresso, in: Capsule())
      } else if let focused {
        if focused.defeats(slot.ideology) {
          Text("✓ Wins")
            .font(.system(size: uniformMetaSize, weight: .bold))
            .foregroundStyle(theme.palette.winEmerald)
            .lineLimit(1)
        } else {
          Text("✕ Loses")
            .font(.system(size: uniformMetaSize, weight: .bold))
            .foregroundStyle(theme.palette.loseCrimson)
            .lineLimit(1)
        }
      } else if slot.isActive {
        Text("Win \(compactWin)")
          .font(.system(size: uniformMetaSize, weight: .semibold))
          .monospacedDigit()
          .foregroundStyle(
            slot.ideology == playerBase
              ? theme.palette.youGoldDeep
              : theme.palette.inkSecondary
          )
          .lineLimit(1)
      } else {
        Text("LOCKED")
          .font(.system(size: 8.5, weight: .bold))
          .tracking(0.4)
          .foregroundStyle(theme.palette.inkMuted.opacity(0.85))
          .lineLimit(1)
      }
    }
    .frame(width: radius * 0.72, height: max(48, radius * 0.44))
    .offset(x: pos.x, y: pos.y)
    .accessibilityHidden(true)
  }

  /// Strictly-inscribed 44×44 circular hit zone at each wedge's polar centroid.
  /// Its 22pt radius stays strictly inside the 72° wedge's inscribed circle (≥35pt even on 200pt wheels),
  /// guaranteeing zero cross-wedge mis-casts while giving VoiceOver & XCUITest exact non-overlapping buttons.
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

  // MARK: - Center Brass Spindle Hub (Strictly Non-Button)

  private func centerHub(diameter: CGFloat) -> some View {
    let transition = focused.flatMap { anchor.dialTransition(for: $0) }
    return ZStack {
      Circle()
        .fill(theme.palette.vellumElevated)
        .overlay(Circle().stroke(theme.palette.inkPrimary.opacity(0.72), lineWidth: 1.5))
      Circle()
        .inset(by: 4)
        .fill(theme.palette.brassSoft.opacity(0.65))
        .overlay(
          Circle()
            .inset(by: 4)
            .stroke(theme.palette.brassAccent, lineWidth: 1.5)
        )

      Group {
        switch transition?.direction {
        case .left:
          Image(systemName: "arrow.clockwise")
            .font(.system(size: diameter * 0.34, weight: .bold))
            .foregroundStyle(theme.palette.inkPrimary)
        case .right:
          Image(systemName: "arrow.counterclockwise")
            .font(.system(size: diameter * 0.34, weight: .bold))
            .foregroundStyle(theme.palette.inkPrimary)
        case .hold:
          Image(systemName: "scope")
            .font(.system(size: diameter * 0.32, weight: .bold))
            .foregroundStyle(theme.palette.youGoldDeep)
        case nil:
          Image(systemName: "sparkle")
            .font(.system(size: diameter * 0.34, weight: .bold))
            .foregroundStyle(theme.palette.brassAccent)
        }
      }
    }
    .frame(width: diameter, height: diameter)
  }

  // MARK: - Upright Outer-Rim 2× Jewels

  private enum JewelKind {
    case you
    case opp
    case both
  }

  private func jewelKind(for ideology: Ideology) -> JewelKind? {
    let isYou = ideology == playerBase
    let isOpp = ideology == opponentBase
    if isYou && isOpp { return .both }
    if isYou { return .you }
    if isOpp { return .opp }
    return nil
  }

  private func outerRimJewel(
    kind: JewelKind,
    atDegrees deg: Double,
    radius: CGFloat
  ) -> some View {
    let rad = deg * .pi / 180.0
    let cosVal = cos(rad)
    let sinVal = sin(rad)
    // Place side jewels outside the rim at the top-outer shoulder of the side wedge so even
    // 12-character names (CONSERVATIVE / REACTIONARY) and split BOTH 2× jewels never cover wedge text.
    let isSide = abs(cosVal) > 0.7
    let x = isSide ? (cosVal > 0 ? radius + 12 : -(radius + 12)) : cosVal * (radius + 6)
    let y = isSide ? -(radius * 0.56) : sinVal * (radius + 14)

    return Group {
      switch kind {
      case .you:
        Text("★ YOU 2×")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkOnDark)
          .padding(.horizontal, 8)
          .padding(.vertical, 3.5)
          .background(theme.palette.youGold, in: Capsule())
          .overlay(Capsule().stroke(theme.palette.vellumElevated, lineWidth: 2))
          .shadow(color: .black.opacity(0.12), radius: 3, y: 1)

      case .opp:
        Text("★ OPP 2×")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkOnDark)
          .padding(.horizontal, 8)
          .padding(.vertical, 3.5)
          .background(theme.palette.oppCobalt, in: Capsule())
          .overlay(Capsule().stroke(theme.palette.vellumElevated, lineWidth: 2))
          .shadow(color: .black.opacity(0.12), radius: 3, y: 1)

      case .both:
        HStack(spacing: 0) {
          Text("★ BOTH")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkOnDark)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 3.5)
            .background(theme.palette.youGold)
          Text("2×")
            .font(theme.typography.jewelBadge)
            .foregroundStyle(theme.palette.inkOnDark)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 3.5)
            .background(theme.palette.oppCobalt)
        }
        .clipShape(Capsule())
        .overlay(Capsule().stroke(theme.palette.vellumElevated, lineWidth: 2))
        .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
      }
    }
    .lineLimit(1)
    .fixedSize()
    .offset(x: x, y: y)
  }

  private func sliceAccessibilityLabel(for slot: SliceSlot, isFocused: Bool) -> String {
    let winPts = Scoring.halfPointsForWin(pick: slot.ideology, base: playerBase, rules: rules)
    let compactWin = HalfPointFormatter.formatCompactWin(winPts)
    var parts = [slot.ideology.displayName]
    if slot.ideology == playerBase { parts.append("your 2x base") }
    if slot.ideology == opponentBase { parts.append("opponent 2x base") }
    if !slot.isActive {
      parts.append("locked this turn")
      if let focused {
        parts.append(
          focused.defeats(slot.ideology)
            ? "your focused pick wins against this"
            : "your focused pick loses to this"
        )
      }
    } else if isFocused {
      parts.append("focused, win \(compactWin), tap again to cast")
    } else if let focused {
      parts.append(
        focused.defeats(slot.ideology)
          ? "your focused pick wins against this, tap to preview \(slot.ideology.displayName)"
          : "your focused pick loses to this, tap to preview \(slot.ideology.displayName)"
      )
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
