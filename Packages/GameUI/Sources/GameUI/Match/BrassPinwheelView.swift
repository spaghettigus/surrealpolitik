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

  public var body: some View {
    let radius = diameter * 0.5
    let hubDiameter = diameter * 0.24
    let isDarkDial = theme.pinwheel.isDarkDial

    // Compact invariant rim padding: zero floating outer-rim bonus seals, keeping ONLY the sole
    // 216° Rival Teal Window Arc + tiny ◆ RIVAL anchor marker cleanly clear of surrounding chrome.
    let topPad: CGFloat = 22
    let bottomPad: CGFloat = 20
    let sidePad: CGFloat = diameter < 220 ? 22 : 26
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
            theme.pinwheel.jewelOppFill,
            style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
          )
          .frame(width: diameter + 19, height: diameter + 19)
          .shadow(color: theme.pinwheel.jewelOppFill.opacity(0.28), radius: 3)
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

      // 5. Sole Rival Anchor Diamond Placard (all per-player scores live inline inside every wedge!)
      if let oppSlot = opponentAnchorSlot {
        rivalAnchorPointer(slot: oppSlot, radius: radius)
          .offset(y: centerYOffset)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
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
    .background(
      theme.pinwheel.jewelOppFill,
      in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    )
    .overlay(
      RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
        .stroke(theme.pinwheel.jewelBorder, lineWidth: 1.4)
    )
    .shadow(color: .black.opacity(0.16), radius: 2.5, y: 1)
    .fixedSize()
  }

  private func rivalAnchorPointer(slot: SliceSlot, radius: CGFloat) -> some View {
    pinnedToRim(rivalAnchorChip, for: slot.ideology, radius: radius, isStacked: false)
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
      } else {
        10.6
      }
    let uniformMetaSize: CGFloat = diameter < 224 ? 9.8 : 10.6

    return VStack(spacing: isFocused || isLockedIn ? 2.5 : 2) {
      if !slot.isActive {
        Image(systemName: isFlipFlop ? "arrow.left.arrow.right" : "lock.fill")
          .font(.system(size: 8.5, weight: .bold))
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
        .background(
          theme.pinwheel.jewelYouFill,
          in: RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius))
      } else if isFocused {
        Text(isFlipFlop ? "FLIP \(yourCompact)" : "CAST \(yourCompact)")
          .font(.system(size: max(9.0, uniformMetaSize - 0.4), weight: .heavy, design: .serif))
          .tracking(0.3)
          .monospacedDigit()
          .foregroundStyle(theme.pinwheel.castPillInk)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
          .padding(.horizontal, 9)
          .padding(.vertical, 3.5)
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
        // Inline dual-player score row (`+7 | +5` in You charcoal/ivory vs Rival teal/cyan)
        // on EVERY wedge so both players' exact upside is stationary and readable at a glance.
        HStack(spacing: 3) {
          Text(yourCompact)
            .foregroundStyle(
              !slot.isActive && !isFlipFlop
                ? theme.pinwheel.lockedTitleInk
                : theme.pinwheel.baseMetaInk
            )
          Text("|")
            .foregroundStyle(theme.pinwheel.lockedTitleInk.opacity(0.65))
          Text(oppCompact)
            .foregroundStyle(theme.pinwheel.jewelOppFill)
        }
        .font(.system(size: uniformMetaSize, weight: .heavy))
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.74)
      }
    }
    .frame(width: radius * 0.74, height: max(46, radius * 0.44))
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

  // MARK: - Rival Anchor Outer Rim Geometry

  /// Width of the alignment box that holds a side marker against its inner edge.
  private static let sideSealSpan: CGFloat = 68

  private static func isSideSlot(_ ideology: Ideology) -> Bool {
    ideology == .liberal || ideology == .conservative
  }

  /// Fixed-compass outer-rim offset for the sole `◆ RIVAL` marker pinned just outside the rival arc.
  private func rimAnchorOffset(
    for ideology: Ideology,
    radius: CGFloat,
    isStacked: Bool
  ) -> CGPoint {
    let outerArcRadius = radius + 11.5
    let sideY = outerArcRadius * (isStacked ? 0.72 : 0.64)
    let sealHalfHeight: CGFloat = isStacked ? 18.0 : 10.0
    let yTop = max(0, sideY - sealHalfHeight)
    let chordAtTop = sqrt(max(0, outerArcRadius * outerArcRadius - yTop * yTop))
    let sideCenterX = chordAtTop + 4 + Self.sideSealSpan * 0.5
    switch ideology {
    case .radical:
      return CGPoint(x: -(radius * 0.58), y: -(radius + 14))
    case .reactionary:
      return CGPoint(x: radius * 0.58, y: -(radius + 14))
    case .liberal:
      return CGPoint(x: -sideCenterX, y: sideY)
    case .conservative:
      return CGPoint(x: sideCenterX, y: sideY)
    case .moderate:
      return CGPoint(x: 0, y: radius + 15)
    }
  }

  private func pinnedToRim(
    _ seal: some View,
    for ideology: Ideology,
    radius: CGFloat,
    isStacked: Bool
  ) -> some View {
    let pt = rimAnchorOffset(for: ideology, radius: radius, isStacked: isStacked)
    let innerEdge: Alignment =
      switch ideology {
      case .liberal: .trailing
      case .conservative: .leading
      default: .center
      }
    return
      seal
      .frame(width: Self.isSideSlot(ideology) ? Self.sideSealSpan : nil, alignment: innerEdge)
      .offset(x: pt.x, y: pt.y)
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
