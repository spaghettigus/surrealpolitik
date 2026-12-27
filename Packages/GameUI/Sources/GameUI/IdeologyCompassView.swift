import CoreGraphics
import GameCore
import SwiftUI

/// Pure deterministic geometry for the 5-node horseshoe/arch ideology compass.
public nonisolated struct IdeologyCompassLayout: Equatable, Sendable {
  public let size: CGSize
  public let nodeDiameter: CGFloat
  public let nodeCenters: [Ideology: CGPoint]
  public let labelCenters: [Ideology: CGPoint]
  public let labelFrames: [Ideology: CGRect]
  public let bottomArcControlPoint: CGPoint

  /// Fixed canvas height for the compass arch (independent of available width).
  public static func canvasHeight(compact: Bool = false) -> CGFloat {
    compact ? 216 : 240
  }

  /// Computes deterministic node centers, label frames, and closing arc geometry
  /// inside `width`, preserving circular order 0...4 with zero clipping or overlap.
  public static func compute(in width: CGFloat, compact: Bool = false) -> IdeologyCompassLayout {
    let safeWidth = max(width, 280)
    let height = canvasHeight(compact: compact)
    let nodeDiameter: CGFloat = compact ? 46 : 50
    let radius = nodeDiameter / 2
    let edgeInset: CGFloat = 4
    let outerPad: CGFloat = compact ? 32 : 36
    let midX = safeWidth / 2

    let archSpan = min(safeWidth - 2 * outerPad, 380)
    let halfSpan = archSpan / 2
    let upperDX = halfSpan * 0.62

    let labelHeight: CGFloat = compact ? 18 : 20
    let labelGap: CGFloat = compact ? 6 : 7

    // Vertical rows with generous clearance so Row 2 labels sit cleanly below Row 1 circles
    // and Row 1 labels sit cleanly below Row 0 label.
    let row0LabelTop: CGFloat = 4
    let row0NodeY = row0LabelTop + labelHeight + labelGap + radius

    let row1LabelTop: CGFloat = compact ? 36 : 40
    let row1NodeY = row1LabelTop + labelHeight + labelGap + radius

    let row2LabelTop: CGFloat = compact ? 120 : 132
    let row2NodeY = row2LabelTop + labelHeight + labelGap + radius

    let nodeCenters: [Ideology: CGPoint] = [
      .radical: CGPoint(x: midX - halfSpan, y: row2NodeY),
      .liberal: CGPoint(x: midX - upperDX, y: row1NodeY),
      .moderate: CGPoint(x: midX, y: row0NodeY),
      .conservative: CGPoint(x: midX + upperDX, y: row1NodeY),
      .reactionary: CGPoint(x: midX + halfSpan, y: row2NodeY),
    ]

    var labelCenters: [Ideology: CGPoint] = [:]
    var labelFrames: [Ideology: CGRect] = [:]

    for ideology in Ideology.allCases {
      guard let center = nodeCenters[ideology] else { continue }
      let estWidth = estimatedLabelWidth(for: ideology, compact: compact)
      let halfLabelWidth = estWidth / 2
      let minCenterX = edgeInset + halfLabelWidth
      let maxCenterX = safeWidth - edgeInset - halfLabelWidth
      let clampedX = min(max(center.x, minCenterX), maxCenterX)
      let labelCenterY = center.y - radius - labelGap - (labelHeight / 2)

      labelCenters[ideology] = CGPoint(x: clampedX, y: labelCenterY)
      labelFrames[ideology] = CGRect(
        x: clampedX - halfLabelWidth,
        y: labelCenterY - (labelHeight / 2),
        width: estWidth,
        height: labelHeight
      )
    }

    let bottomArcControlPoint = CGPoint(x: midX, y: height - 4)

    return IdeologyCompassLayout(
      size: CGSize(width: safeWidth, height: height),
      nodeDiameter: nodeDiameter,
      nodeCenters: nodeCenters,
      labelCenters: labelCenters,
      labelFrames: labelFrames,
      bottomArcControlPoint: bottomArcControlPoint
    )
  }

  /// Conservative label width estimates sized to remain non-overlapping up through accessibility1.
  private static func estimatedLabelWidth(for ideology: Ideology, compact: Bool) -> CGFloat {
    switch ideology {
    case .radical: compact ? 68 : 72
    case .liberal: compact ? 64 : 68
    case .moderate: compact ? 76 : 82
    case .conservative: compact ? 106 : 114
    case .reactionary: compact ? 98 : 106
    }
  }
}

/// Interactive 1920s engraved 5-node horseshoe/arch ideology compass.
public struct IdeologyCompassView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var selectionFeedbackCount: Int = 0

  public let selected: Ideology?
  public let playerBase: Ideology
  public let isEnabled: Bool
  public let compact: Bool
  public let onSelect: (Ideology) -> Void

  public init(
    selected: Ideology?,
    playerBase: Ideology,
    isEnabled: Bool = true,
    compact: Bool = false,
    onSelect: @escaping (Ideology) -> Void
  ) {
    self.selected = selected
    self.playerBase = playerBase
    self.isEnabled = isEnabled
    self.compact = compact
    self.onSelect = onSelect
  }

  /// Canonical 1-line readout listing the exact two ideologies defeated by `ideology`.
  public static func defeatsReadout(for ideology: Ideology) -> String {
    let targets = Ideology.allCases
      .filter { ideology.defeats($0) }
      .sorted { lhs, rhs in
        let d1 = (lhs.rawValue - ideology.rawValue + 5) % 5
        let d2 = (rhs.rawValue - ideology.rawValue + 5) % 5
        return d1 < d2
      }
    let targetNames = targets.map { $0.displayName.uppercased() }.joined(separator: " & ")
    return "\(ideology.displayName.uppercased()) DEFEATS \(targetNames)"
  }

  /// Dynamic payoff multiplier label derived from `GameCore.Scoring.halfPointsForWin`.
  public static func multiplierLabel(for ideology: Ideology, base: Ideology) -> String {
    let halfPoints = Scoring.halfPointsForWin(pick: ideology, base: base)
    if halfPoints.isMultiple(of: 2) {
      return "\(halfPoints / 2)x"
    }
    return "\(halfPoints / 2).5x"
  }

  public var body: some View {
    VStack(spacing: NewsprintTokens.Spacing.xs) {
      GeometryReader { proxy in
        let layout = IdeologyCompassLayout.compute(in: proxy.size.width, compact: compact)
        compassCanvas(layout: layout)
          .frame(width: layout.size.width, height: layout.size.height)
      }
      .frame(height: IdeologyCompassLayout.canvasHeight(compact: compact))

      defeatsReadoutBar
    }
    .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: selected)
    .sensoryFeedback(.selection, trigger: selectionFeedbackCount) { _, _ in
      !reduceMotion
    }
  }

  // MARK: - Compass Canvas

  private func compassCanvas(layout: IdeologyCompassLayout) -> some View {
    ZStack {
      engravedTrackLayer(layout: layout)
      if let selected {
        defeatsArrowsLayer(selected: selected, layout: layout)
      }
      nodeLabelsLayer(layout: layout)
      interactiveNodesLayer(layout: layout)
    }
  }

  // MARK: - Engraved Horseshoe Track & Closing Arc

  private func engravedTrackLayer(layout: IdeologyCompassLayout) -> some View {
    Canvas { context, _ in
      let orderedPoints = Ideology.allCases.compactMap { layout.nodeCenters[$0] }
      guard orderedPoints.count == 5 else { return }

      let upperArch = smoothArchPath(through: orderedPoints)
      context.stroke(
        upperArch,
        with: .color(NewsprintTokens.Colors.hatch),
        style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)
      )
      context.stroke(
        upperArch,
        with: .color(NewsprintTokens.Colors.rule.opacity(0.45)),
        style: StrokeStyle(lineWidth: NewsprintTokens.Border.hairline, lineCap: .round)
      )

      var closingArc = Path()
      closingArc.move(to: orderedPoints[0])
      closingArc.addQuadCurve(to: orderedPoints[4], control: layout.bottomArcControlPoint)
      context.stroke(
        closingArc,
        with: .color(NewsprintTokens.Colors.rule.opacity(0.45)),
        style: StrokeStyle(
          lineWidth: NewsprintTokens.Border.hairline,
          lineCap: .round,
          dash: [4, 4]
        )
      )
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  // MARK: - Live Directed Defeats Arrows

  private func defeatsArrowsLayer(selected: Ideology, layout: IdeologyCompassLayout) -> some View {
    Canvas { context, _ in
      guard let origin = layout.nodeCenters[selected] else { return }
      let inkColor = NewsprintTokens.Colors.ideologyInk(for: selected)
      let radius = layout.nodeDiameter / 2
      let startPad = radius + 7
      let endPad = radius + 5
      let targets = Ideology.allCases.filter { selected.defeats($0) }

      for target in targets {
        guard let destination = layout.nodeCenters[target] else { continue }
        drawArrow(
          in: &context,
          from: origin,
          to: destination,
          selected: selected,
          target: target,
          layout: layout,
          startPad: startPad,
          endPad: endPad,
          color: inkColor
        )
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private func drawArrow(
    in context: inout GraphicsContext,
    from origin: CGPoint,
    to destination: CGPoint,
    selected: Ideology,
    target: Ideology,
    layout: IdeologyCompassLayout,
    startPad: CGFloat,
    endPad: CGFloat,
    color: Color
  ) {
    let dx = destination.x - origin.x
    let dy = destination.y - origin.y
    let distance = hypot(dx, dy)
    guard distance > startPad + endPad + 6 else { return }

    let controlPoint = arrowControlPoint(
      from: origin,
      to: destination,
      selected: selected,
      target: target,
      layout: layout
    )

    let startDir = normalizedVector(from: origin, to: controlPoint)
    let endDir = normalizedVector(from: controlPoint, to: destination)

    let startPoint = CGPoint(
      x: origin.x + startDir.dx * startPad,
      y: origin.y + startDir.dy * startPad
    )
    let tipPoint = CGPoint(
      x: destination.x - endDir.dx * endPad,
      y: destination.y - endDir.dy * endPad
    )

    let headLength: CGFloat = 9
    let headHalfWidth: CGFloat = 4.5
    let shaftEnd = CGPoint(
      x: tipPoint.x - endDir.dx * (headLength * 0.72),
      y: tipPoint.y - endDir.dy * (headLength * 0.72)
    )

    var shaft = Path()
    shaft.move(to: startPoint)
    shaft.addQuadCurve(to: shaftEnd, control: controlPoint)
    context.stroke(
      shaft,
      with: .color(color),
      style: StrokeStyle(lineWidth: NewsprintTokens.Border.rule, lineCap: .round)
    )

    let perp = CGVector(dx: -endDir.dy, dy: endDir.dx)
    let baseCenter = CGPoint(
      x: tipPoint.x - endDir.dx * headLength,
      y: tipPoint.y - endDir.dy * headLength
    )
    let leftWing = CGPoint(
      x: baseCenter.x + perp.dx * headHalfWidth,
      y: baseCenter.y + perp.dy * headHalfWidth
    )
    let rightWing = CGPoint(
      x: baseCenter.x - perp.dx * headHalfWidth,
      y: baseCenter.y - perp.dy * headHalfWidth
    )

    var arrowHead = Path()
    arrowHead.move(to: tipPoint)
    arrowHead.addLine(to: leftWing)
    arrowHead.addLine(to: rightWing)
    arrowHead.closeSubpath()
    context.fill(arrowHead, with: .color(color))
  }

  /// Gently bows horizontal chords so they harmonize with the arch and clear neighboring nodes.
  private func arrowControlPoint(
    from origin: CGPoint,
    to destination: CGPoint,
    selected: Ideology,
    target: Ideology,
    layout: IdeologyCompassLayout
  ) -> CGPoint {
    let midX = (origin.x + destination.x) / 2
    let midY = (origin.y + destination.y) / 2

    if selected == .reactionary && target == .radical {
      return CGPoint(x: midX, y: (midY + layout.bottomArcControlPoint.y) / 2)
    }
    if selected == .conservative && target == .liberal {
      return CGPoint(x: midX, y: midY + 14)
    }
    return CGPoint(x: midX, y: midY)
  }

  // MARK: - Ideology Name Labels (Above Circles)

  private func nodeLabelsLayer(layout: IdeologyCompassLayout) -> some View {
    ForEach(Ideology.allCases, id: \.self) { ideology in
      if let labelCenter = layout.labelCenters[ideology],
        let labelFrame = layout.labelFrames[ideology]
      {
        let isSelected = selected == ideology
        let isDefeatedTarget = selected?.defeats(ideology) ?? false
        let labelColor: Color =
          if isSelected {
            NewsprintTokens.Colors.ideologyInk(for: ideology)
          } else if isDefeatedTarget {
            NewsprintTokens.Colors.ink
          } else {
            NewsprintTokens.Colors.inkSecondary
          }

        Text(ideology.displayName)
          .font(NewsprintTokens.Typography.compassLabel)
          .tracking(NewsprintTokens.Tracking.tight)
          .foregroundStyle(labelColor)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
          .frame(width: labelFrame.width, height: labelFrame.height)
          .position(labelCenter)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
      }
    }
  }

  // MARK: - Interactive Circle Nodes

  private func interactiveNodesLayer(layout: IdeologyCompassLayout) -> some View {
    ForEach(Ideology.allCases, id: \.self) { ideology in
      if let center = layout.nodeCenters[ideology] {
        compassNodeButton(ideology: ideology, diameter: layout.nodeDiameter)
          .position(center)
      }
    }
  }

  private func compassNodeButton(ideology: Ideology, diameter: CGFloat) -> some View {
    let isSelected = selected == ideology
    let isDefeatedTarget = selected?.defeats(ideology) ?? false
    let multiplier = Self.multiplierLabel(for: ideology, base: playerBase)
    let nodeInk = NewsprintTokens.Colors.ideologyInk(for: ideology)
    let selectedInk = selected.map { NewsprintTokens.Colors.ideologyInk(for: $0) } ?? nodeInk
    let readout = Self.defeatsReadout(for: ideology)

    return Button {
      selectionFeedbackCount += 1
      onSelect(ideology)
    } label: {
      ZStack {
        if isSelected {
          // Double concentric outer ring + crisp paper gap for grayscale/colorblind clarity.
          Circle()
            .fill(NewsprintTokens.Colors.paper)
            .frame(width: diameter + 10, height: diameter + 10)
          Circle()
            .strokeBorder(nodeInk, lineWidth: NewsprintTokens.Border.rule)
            .frame(width: diameter + 10, height: diameter + 10)
          Circle()
            .fill(nodeInk)
            .frame(width: diameter, height: diameter)
          Circle()
            .strokeBorder(
              NewsprintTokens.Colors.stampInnerRule,
              lineWidth: NewsprintTokens.Border.hairline
            )
            .frame(width: diameter - 5, height: diameter - 5)
        } else if isDefeatedTarget {
          // Dashed target ring linking arrow endpoint to defeated node.
          Circle()
            .fill(NewsprintTokens.Colors.paperElevated)
            .frame(width: diameter, height: diameter)
          Circle()
            .fill(NewsprintTokens.Colors.ideologyTint(for: ideology))
            .frame(width: diameter, height: diameter)
          Circle()
            .strokeBorder(nodeInk, lineWidth: NewsprintTokens.Border.hairline)
            .frame(width: diameter, height: diameter)
          Circle()
            .strokeBorder(
              selectedInk,
              style: StrokeStyle(
                lineWidth: NewsprintTokens.Border.rule,
                lineCap: .round,
                dash: [4, 3]
              )
            )
            .frame(width: diameter + 8, height: diameter + 8)
        } else {
          Circle()
            .fill(NewsprintTokens.Colors.paperElevated)
            .frame(width: diameter, height: diameter)
          Circle()
            .strokeBorder(nodeInk, lineWidth: NewsprintTokens.Border.rule)
            .frame(width: diameter, height: diameter)
        }

        Text(multiplier)
          .font(NewsprintTokens.Typography.compassMultiplier)
          .monospacedDigit()
          .foregroundStyle(
            isSelected ? NewsprintTokens.Colors.inkOnDark : NewsprintTokens.Colors.ink
          )
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      .frame(width: diameter, height: diameter)
      .overlay(alignment: .topTrailing) {
        if isSelected {
          Rectangle()
            .fill(nodeInk)
            .frame(
              width: NewsprintTokens.Layout.cornerMarkSize,
              height: NewsprintTokens.Layout.cornerMarkSize
            )
            .overlay(
              Rectangle()
                .stroke(NewsprintTokens.Colors.paper, lineWidth: NewsprintTokens.Border.hairline)
            )
            .rotationEffect(.degrees(45))
            .offset(x: 2, y: -2)
        }
      }
      .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .disabled(!isEnabled)
    .opacity(isEnabled ? 1 : 0.7)
    .accessibilityIdentifier("compass.node.\(ideology.rawValue)")
    .accessibilityLabel("\(ideology.displayName), \(multiplier) win payoff")
    .accessibilityValue(isSelected ? "Selected, \(readout)" : "")
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

  // MARK: - 1-Line Defeats Readout

  private var defeatsReadoutBar: some View {
    let text = selected.map { Self.defeatsReadout(for: $0) } ?? " "
    let tint =
      selected.map { NewsprintTokens.Colors.ideologyInk(for: $0) }
      ?? NewsprintTokens.Colors.inkSecondary

    return Text(text)
      .font(NewsprintTokens.Typography.compassReadout)
      .tracking(NewsprintTokens.Tracking.tight)
      .foregroundStyle(tint)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, NewsprintTokens.Spacing.xs)
      .opacity(selected == nil ? 0 : 1)
      .accessibilityIdentifier("compass.defeatsReadout")
  }

  // MARK: - Geometry Helpers

  private func smoothArchPath(through points: [CGPoint]) -> Path {
    var path = Path()
    guard points.count >= 2 else { return path }
    path.move(to: points[0])

    for index in 0..<(points.count - 1) {
      let p0 = index > 0 ? points[index - 1] : points[index]
      let p1 = points[index]
      let p2 = points[index + 1]
      let p3 = index + 2 < points.count ? points[index + 2] : points[index + 1]

      let c1 = CGPoint(
        x: p1.x + (p2.x - p0.x) / 6,
        y: p1.y + (p2.y - p0.y) / 6
      )
      let c2 = CGPoint(
        x: p2.x - (p3.x - p1.x) / 6,
        y: p2.y - (p3.y - p1.y) / 6
      )
      path.addCurve(to: p2, control1: c1, control2: c2)
    }
    return path
  }

  private func normalizedVector(from start: CGPoint, to end: CGPoint) -> CGVector {
    let dx = end.x - start.x
    let dy = end.y - start.y
    let length = hypot(dx, dy)
    guard length > 0.001 else { return CGVector(dx: 1, dy: 0) }
    return CGVector(dx: dx / length, dy: dy / length)
  }
}
