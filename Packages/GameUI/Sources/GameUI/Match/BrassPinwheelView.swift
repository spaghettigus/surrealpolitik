import GameCore
import SwiftUI

/// Fixed 5-Slice Compass Dial with a rotating 144° steel-engraved brass shutter hood,
/// Horseshoe ideology washes, equally-spaced inline `+N | +N` payoff scores, and a slim
/// engraved brass bezel enamel inlay marking the rival's active 3-slice window.
/// - All 5 ideology wedges stay fixed at their compass positions:
///   Moderate 90° (6:00), Liberal 162° (8:24), Radical 234° (10:48),
///   Reactionary 306° (1:12), Conservative 18° (3:36).
/// - The 144° recessed hatched shutter rotates around `anchor` to mask the 2 shuttered wedges,
///   leaving a bright 216° open aperture for the 3 primary choices (shuttered wedges remain
///   playable as `-1%` Flip-Flops under RuleSet v6).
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
  public let rivalAccentFill: Color?
  public let rivalWheelInk: Color?
  public let castConfirmPulseCount: Int
  public let onTapSlice: (Ideology) -> Void
  public let onTapCast: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var shutterRotationDegrees: Double
  @State private var isCastPulseVisible: Bool = false
  @State private var castPulseTask: Task<Void, Never>?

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
    rivalAccentFill: Color? = nil,
    rivalWheelInk: Color? = nil,
    castConfirmPulseCount: Int = 0,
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
    self.rivalAccentFill = rivalAccentFill
    self.rivalWheelInk = rivalWheelInk
    self.castConfirmPulseCount = castConfirmPulseCount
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

  /// Signed shortest rotation in degrees `[-180, 180)` from `current` to `target`. Accepts
  /// an accumulated `current` angle, so the shutter never spins the long way across `0°/360°`.
  public static func shortestSignedDelta(from current: Double, to target: Double) -> Double {
    let diff = (target - current).truncatingRemainder(dividingBy: 360.0)
    return (diff + 540.0).truncatingRemainder(dividingBy: 360.0) - 180.0
  }

  /// Half of the 144° shutter hood, which is centred opposite `anchor`.
  private static let shutterHalfAngle: Double = 72.0

  /// The wedges whose centres sit under the shutter hood when it is turned to `anchor`.
  public static func shutterCoveredIdeologies(for anchor: Ideology) -> Set<Ideology> {
    let hoodCenter = fixedCompassDegrees(for: anchor) + 180.0
    return Set(
      Ideology.allCases.filter {
        shortestAngularDistance(from: hoodCenter, to: fixedCompassDegrees(for: $0))
          < shutterHalfAngle
      }
    )
  }

  /// The wedge under `location`, in the dial's own `2r × 2r` coordinates. `nil` inside the hub
  /// or outside the rim.
  public static func polarIdeology(
    at location: CGPoint,
    radius: CGFloat,
    hubRadius: CGFloat
  ) -> Ideology? {
    let dx = location.x - radius
    let dy = location.y - radius
    let dist = hypot(dx, dy)
    guard dist >= hubRadius, dist <= radius else { return nil }

    let tapDeg = atan2(dy, dx) * 180.0 / .pi
    return Ideology.allCases.min {
      shortestAngularDistance(from: tapDeg, to: fixedCompassDegrees(for: $0))
        < shortestAngularDistance(from: tapDeg, to: fixedCompassDegrees(for: $1))
    }
  }

  /// Hatch stroke opacities on the shutter hood.
  static func shutterHatchOpacities(isDarkDial: Bool) -> (primary: Double, cross: Double) {
    isDarkDial ? (primary: 0.20, cross: 0.10) : (primary: 0.12, cross: 0.06)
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

  private var resolvedRivalAccent: Color {
    rivalAccentFill ?? theme.pinwheel.jewelOppFill
  }

  private var resolvedRivalWheelInk: Color {
    rivalWheelInk ?? theme.pinwheel.jewelOppFill
  }

  public var body: some View {
    let radius = diameter * 0.5
    let hubDiameter = diameter * 0.24
    let isDarkDial = theme.pinwheel.isDarkDial

    // Tight invariant rim padding — bezel inlay / rim pips stay flush to the engraved brass ring
    // with zero bulky floating outer boxes.
    let topPad: CGFloat = 10
    let bottomPad: CGFloat = 10
    let sidePad: CGFloat = 14
    let centerYOffset = (topPad - bottomPad) * 0.5

    ZStack {
      // 1. Engraved Brass Bezel + 5 Fixed Wedges + Rotating Brass Shutter + Rival Indicator
      ZStack {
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

        // Engraved enamel inlay nestled flush along the brass bezel groove for rival's 3-slice window
        if let oppSlot = opponentAnchorSlot {
          let inlayDiameter = diameter + 10.5
          let inlayRadius = inlayDiameter * 0.5
          let startDeg = oppSlot.centerDegrees - 106.0
          let endDeg = oppSlot.centerDegrees + 106.0

          RivalActiveArcShape(
            startAngle: .degrees(startDeg),
            endAngle: .degrees(endDeg)
          )
          .stroke(
            theme.pinwheel.jewelBorder.opacity(isDarkDial ? 0.55 : 0.72),
            style: StrokeStyle(lineWidth: 4.2, lineCap: .round)
          )
          .frame(width: inlayDiameter, height: inlayDiameter)
          .allowsHitTesting(false)

          RivalActiveArcShape(
            startAngle: .degrees(startDeg),
            endAngle: .degrees(endDeg)
          )
          .stroke(
            resolvedRivalAccent.opacity(isDarkDial ? 0.94 : 0.88),
            style: StrokeStyle(lineWidth: 2.6, lineCap: .round)
          )
          .frame(width: inlayDiameter, height: inlayDiameter)
          .allowsHitTesting(false)

          // Twin tiny engraved end-cap studs + riveted anchor diamond right on the brass bezel
          ForEach([startDeg, endDeg], id: \.self) { capDeg in
            let rad = capDeg * .pi / 180.0
            Circle()
              .fill(resolvedRivalAccent)
              .overlay(Circle().stroke(theme.pinwheel.jewelBorder, lineWidth: 0.9))
              .frame(width: 4.4, height: 4.4)
              .offset(x: cos(rad) * inlayRadius, y: sin(rad) * inlayRadius)
              .allowsHitTesting(false)
          }

          let anchorRad = oppSlot.centerDegrees * .pi / 180.0
          Rectangle()
            .fill(resolvedRivalAccent)
            .overlay(Rectangle().stroke(theme.pinwheel.jewelBorder, lineWidth: 1.1))
            .frame(width: 6.8, height: 6.8)
            .rotationEffect(.degrees(45))
            .offset(x: cos(anchorRad) * inlayRadius, y: sin(anchorRad) * inlayRadius)
            .allowsHitTesting(false)
        }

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
        ZStack {
          ForEach(slots) { slot in
            wedgeVisual(for: slot)
          }
        }
        .animation(shutterAnimation, value: anchor)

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

        // Focused/locked-in crisp 2.4pt Gazette frame sits cleanly on top of spokes (including Flip-Flops!)
        ForEach(slots) { slot in
          if (slot.isActive || rules.allowFlipFlop)
            && (focused == slot.ideology || lockedInPick == slot.ideology)
          {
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
      ZStack {
        ForEach(slots) { slot in
          wedgeLabelVisual(for: slot, radius: radius)
            .offset(y: centerYOffset)
            .allowsHitTesting(false)
        }
      }
      .animation(shutterAnimation, value: anchor)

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

      // 5. Tactile rubber-stamp ink confirmation ring emitted when the wheel stays visible after a
      // live ballot cast (online lock-in while awaiting rival; offline practice resolves directly
      // into Reveal without delaying input). Skipped in Reduce Motion; driven via `.onChange` so
      // recreating the wheel on later turns never replays a stale ring.
      if !reduceMotion && isCastPulseVisible {
        Circle()
          .stroke(theme.palette.brassGoldBright.opacity(0.78), lineWidth: 2.5)
          .frame(width: diameter + 10, height: diameter + 10)
          .scaleEffect(1.06)
          .offset(y: centerYOffset)
          .transition(.opacity.combined(with: .scale(scale: 0.96)))
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
    }
    .frame(width: diameter + sidePad * 2, height: diameter + topPad + bottomPad)
    .dynamicTypeSize(...DynamicTypeSize.large)
    .onChange(of: castConfirmPulseCount) { oldCount, newCount in
      guard newCount > oldCount, !reduceMotion else { return }
      castPulseTask?.cancel()
      withAnimation(.easeOut(duration: 0.14)) {
        isCastPulseVisible = true
      }
      castPulseTask = Task {
        try? await Task.sleep(for: .milliseconds(160))
        guard !Task.isCancelled else { return }
        withAnimation(.easeOut(duration: 0.14)) {
          isCastPulseVisible = false
        }
      }
    }
    .onDisappear {
      castPulseTask?.cancel()
      castPulseTask = nil
      isCastPulseVisible = false
    }
    .onChange(of: anchor) { _, newAnchor in
      let target = Self.fixedCompassDegrees(for: newAnchor)
      let delta = Self.shortestSignedDelta(from: shutterRotationDegrees, to: target)
      if reduceMotion {
        shutterRotationDegrees += delta
      } else {
        withAnimation(shutterAnimation) {
          shutterRotationDegrees += delta
        }
      }
    }
    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: focused)
  }

  private var shutterAnimation: Animation? {
    reduceMotion ? nil : .spring(response: 0.30, dampingFraction: 0.84)
  }

  // MARK: - Rotating 144° Recessed Steel-Engraved Shutter Hood

  private func rotatingShutterHood(diameter: CGFloat, isDarkDial: Bool) -> some View {
    let shutterShape = PinwheelWedgeShape(
      startAngle: .degrees(180.0 - Self.shutterHalfAngle),
      endAngle: .degrees(180.0 + Self.shutterHalfAngle)
    )
    let hatchOpacity = Self.shutterHatchOpacities(isDarkDial: isDarkDial)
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
          with: .color(theme.pinwheel.shutterHatchInk.opacity(hatchOpacity.primary)),
          lineWidth: 0.95
        )
        ctx.stroke(
          hatch2,
          with: .color(theme.pinwheel.shutterHatchInk.opacity(hatchOpacity.cross)),
          lineWidth: 0.7
        )
      }
      .clipShape(shutterShape)

      // Thin neutral grey radial divider separating the 2 inactive shuttered slices + brass bevel lips
      Canvas { ctx, size in
        let c = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
        let r = min(size.width, size.height) * 0.5
        var centerDivider = Path()
        centerDivider.move(to: c)
        centerDivider.addLine(to: CGPoint(x: c.x - r, y: c.y))
        ctx.stroke(
          centerDivider,
          with: .color(
            isDarkDial
              ? Color(red: 0.62, green: 0.64, blue: 0.70).opacity(0.55)
              : Color(red: 0.45, green: 0.46, blue: 0.49).opacity(0.70)
          ),
          lineWidth: 1.1
        )
        for deg in [180.0 - Self.shutterHalfAngle, 180.0 + Self.shutterHalfAngle] {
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

  // MARK: - Polar Hit Mapping (Works Across 0°/360° Seam & 6:00 Moderate)

  private func handlePolarTap(at location: CGPoint, radius: CGFloat, hubRadius: CGFloat) {
    guard
      let ideology = Self.polarIdeology(at: location, radius: radius, hubRadius: hubRadius),
      slots.contains(where: { $0.ideology == ideology && ($0.isActive || rules.allowFlipFlop) })
    else { return }
    if focused == ideology {
      onTapCast()
    } else {
      onTapSlice(ideology)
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
      } else {
        theme.pinwheel.wedgeFill(for: slot.ideology, isSelected: isFocused || isLockedIn)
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
    let isFlipFlop = !slot.isActive && rules.allowFlipFlop
    let isOppFlipFlop =
      rules.allowFlipFlop && !rivalOpenSet.isEmpty && !rivalOpenSet.contains(slot.ideology)
    let pos = labelPosition(for: slot, radius: radius)
    let yourWinPts = Scoring.halfPointsForWin(
      pick: slot.ideology,
      base: playerBase,
      partyBase: playerPartyBase,
      isFlipFlop: isFlipFlop,
      rules: rules
    )
    let oppWinPts = Scoring.halfPointsForWin(
      pick: slot.ideology,
      base: opponentBase,
      partyBase: opponentPartyBase,
      isFlipFlop: isOppFlipFlop,
      rules: rules
    )
    let yourCompact = HalfPointFormatter.formatCompactWin(yourWinPts)
    let oppCompact = HalfPointFormatter.formatCompactWin(oppWinPts)
    let isRivalLocked =
      !rules.allowFlipFlop && !rivalOpenSet.isEmpty && !rivalOpenSet.contains(slot.ideology)
    let uniformTitleSize: CGFloat =
      if diameter < 224 {
        8.6
      } else if diameter < 258 {
        9.6
      } else if diameter < 300 {
        11.0
      } else if diameter < 340 {
        13.2
      } else {
        14.6
      }
    let uniformMetaSize: CGFloat =
      if diameter < 224 {
        9.8
      } else if diameter < 300 {
        11.2
      } else if diameter < 340 {
        13.8
      } else {
        15.6
      }

    return VStack(
      spacing: isFocused || isLockedIn ? (diameter >= 300 ? 4.5 : 2.5) : (diameter >= 300 ? 3.5 : 2)
    ) {
      if !slot.isActive {
        Image(systemName: isFlipFlop ? "arrow.left.arrow.right" : "lock.fill")
          .font(
            .system(size: diameter >= 340 ? 13.0 : (diameter >= 300 ? 11.5 : 8.5), weight: .bold)
          )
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
        let postmarkSize: CGFloat = diameter >= 300 ? 44 : (diameter < 224 ? 32 : 38)
        ZStack {
          Circle()
            .fill(theme.pinwheel.castPillBackground.opacity(0.95))
            .frame(width: postmarkSize, height: postmarkSize)
          Circle()
            .stroke(theme.palette.brassGoldBright, lineWidth: 1.5)
            .frame(width: postmarkSize, height: postmarkSize)
          Circle()
            .stroke(
              theme.palette.brassGoldBright.opacity(0.75),
              style: StrokeStyle(lineWidth: 0.85, dash: [2.5, 2.0])
            )
            .frame(width: postmarkSize - 5, height: postmarkSize - 5)
          VStack(spacing: 0.5) {
            Image(systemName: "lock.fill")
              .font(.system(size: diameter < 224 ? 6.5 : 7.5, weight: .bold))
            Text("CAST")
              .font(.system(size: diameter < 224 ? 7.5 : 8.5, weight: .black, design: .serif))
              .tracking(0.5)
          }
          .foregroundStyle(theme.pinwheel.castPillInk)
        }
        .rotationEffect(.degrees(-8))
        .shadow(color: .black.opacity(0.24), radius: 3, y: 1.5)
        .accessibilityIdentifier("pinwheel.castPostmark")
      } else if isFocused {
        Text(isFlipFlop ? "FLIP \(yourCompact)" : "CAST \(yourCompact)")
          .font(.system(size: max(9.0, uniformMetaSize - 0.4), weight: .heavy, design: .serif))
          .tracking(0.3)
          .monospacedDigit()
          .foregroundStyle(theme.pinwheel.castPillInk)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
          .padding(.horizontal, diameter >= 300 ? 12 : 9)
          .padding(.vertical, diameter >= 300 ? 5 : 3.5)
          .background(
            theme.pinwheel.castPillBackground,
            in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
          )
          .overlay(
            RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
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
        } else if rules.useHorseshoeRules {
          switch focused.horseshoeMatchup(against: slot.ideology) {
          case .defeats:
            Text("✓ Wins")
              .font(.system(size: uniformMetaSize, weight: .bold))
              .foregroundStyle(theme.pinwheel.winInk)
              .lineLimit(1)
          case .losesTo:
            Text("✕ Loses")
              .font(.system(size: uniformMetaSize, weight: .bold))
              .foregroundStyle(theme.pinwheel.loseInk)
              .lineLimit(1)
          case .clash:
            let clashScore = Scoring.scoreTurn(
              p1Move: focused,
              p2Move: slot.ideology,
              p1Base: playerBase,
              p2Base: opponentBase,
              p1PartyBase: playerPartyBase,
              p2PartyBase: opponentPartyBase,
              p1Anchor: anchor,
              p2Anchor: opponentAnchor ?? opponentBase,
              rules: rules
            )
            let clashWord: String =
              if clashScore.p1HalfPoints > clashScore.p2HalfPoints {
                "Win"
              } else if clashScore.p2HalfPoints > clashScore.p1HalfPoints {
                "Lose"
              } else {
                "Tie"
              }
            let clashInk: Color =
              if clashScore.p1HalfPoints > clashScore.p2HalfPoints {
                theme.pinwheel.winInk
              } else if clashScore.p2HalfPoints > clashScore.p1HalfPoints {
                theme.pinwheel.loseInk
              } else {
                theme.pinwheel.metaInk
              }
            HStack(spacing: 1.5) {
              Image(systemName: "bolt.fill")
                .font(.system(size: max(7.5, uniformMetaSize - 1.5), weight: .bold))
              Text(clashWord)
                .font(.system(size: uniformMetaSize, weight: .bold))
            }
            .foregroundStyle(clashInk)
            .lineLimit(1)
          case .mirror:
            EmptyView()
          }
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
      } else {
        // Equally spaced inline dual-player score row (`+7 | +5`) pinned symmetrically around `|`
        let scoreColW: CGFloat =
          if diameter < 224 {
            19
          } else if diameter < 300 {
            22
          } else if diameter < 340 {
            28
          } else {
            33
          }
        HStack(spacing: diameter >= 300 ? 5 : 4) {
          Text(yourCompact)
            .foregroundStyle(
              !slot.isActive && !isFlipFlop
                ? theme.pinwheel.lockedTitleInk
                : theme.pinwheel.baseMetaInk
            )
            .frame(width: scoreColW, alignment: .trailing)
          Text("|")
            .foregroundStyle(theme.pinwheel.lockedTitleInk.opacity(0.65))
          Text(oppCompact)
            .foregroundStyle(resolvedRivalWheelInk)
            .frame(width: scoreColW, alignment: .leading)
        }
        .font(.system(size: uniformMetaSize, weight: .heavy))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.74)
      }
    }
    .frame(width: radius * 0.76, height: max(46, radius * 0.48))
    .offset(x: pos.x, y: pos.y)
    .accessibilityHidden(true)
  }

  /// Strictly-inscribed 44×44 circular hit zone at each wedge's polar centroid.
  private func wedgeCentroidButton(for slot: SliceSlot, radius: CGFloat) -> some View {
    let isFocused = focused == slot.ideology
    let isPlayable = slot.isActive || rules.allowFlipFlop
    let pos = labelPosition(for: slot, radius: radius)

    return Button {
      guard isEnabled, isPlayable else { return }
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
    .disabled(!isEnabled || !isPlayable)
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

  private func sliceAccessibilityLabel(for slot: SliceSlot, isFocused: Bool) -> String {
    let isFlipFlop = !slot.isActive && rules.allowFlipFlop
    let isOppFlipFlop =
      rules.allowFlipFlop && !rivalOpenSet.isEmpty && !rivalOpenSet.contains(slot.ideology)
    let yourWinPts = Scoring.halfPointsForWin(
      pick: slot.ideology,
      base: playerBase,
      partyBase: playerPartyBase,
      isFlipFlop: isFlipFlop,
      rules: rules
    )
    let oppWinPts = Scoring.halfPointsForWin(
      pick: slot.ideology,
      base: opponentBase,
      partyBase: opponentPartyBase,
      isFlipFlop: isOppFlipFlop,
      rules: rules
    )
    let yourCompact = HalfPointFormatter.formatCompactWin(yourWinPts)
    let oppCompact = HalfPointFormatter.formatCompactWin(oppWinPts)
    let hasRivalWheel = !rivalOpenSet.isEmpty
    let isRivalLocked =
      !rules.allowFlipFlop && hasRivalWheel && !rivalOpenSet.contains(slot.ideology)
    var parts = [slot.ideology.displayName]

    parts.append("you \(yourCompact), rival \(oppCompact)")

    if let opponentAnchor, slot.ideology == opponentAnchor {
      parts.append("rival center anchor")
    }

    if hasRivalWheel {
      let inRivalWindow = rivalOpenSet.contains(slot.ideology)
      parts.append(inRivalWindow ? "open on rival's wheel" : "shuttered on rival's wheel")
    }

    if !slot.isActive && !rules.allowFlipFlop {
      parts.append("locked this turn")
      if let focused {
        parts.append(matchupAnnouncement(focused, against: slot.ideology, isLocked: isRivalLocked))
      }
    } else if isFocused {
      parts.append(
        isFlipFlop
          ? "focused flip-flop minus 1 percent, win \(yourCompact), tap again to cast"
          : "focused, win \(yourCompact), tap again to cast"
      )
    } else if let focused {
      let matchup = matchupAnnouncement(focused, against: slot.ideology, isLocked: isRivalLocked)
      parts.append("\(matchup), tap to preview \(slot.ideology.displayName)")
    } else if isFlipFlop {
      parts.append("shuttered flip-flop minus 1 percent, tap to preview")
    } else {
      parts.append("available, tap to preview")
    }
    return parts.joined(separator: ", ")
  }

  /// Mirrors the wedge's visible text for VoiceOver.
  private func matchupAnnouncement(
    _ focused: Ideology,
    against ideology: Ideology,
    isLocked: Bool
  ) -> String {
    if isLocked { return "rival locked, rival cannot pick this" }
    if rules.useHorseshoeRules {
      switch focused.horseshoeMatchup(against: ideology) {
      case .defeats: return "your focused pick wins against this"
      case .losesTo: return "your focused pick loses to this"
      case .clash: return "conviction clash against this"
      case .mirror: return "authentic mirror against this"
      }
    }
    return focused.defeats(ideology)
      ? "your focused pick wins against this"
      : "your focused pick loses to this"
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
