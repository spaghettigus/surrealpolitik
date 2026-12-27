import GameCore
import SwiftUI

/// Single avatar rendering boundary. Phase 2 draws a 1920s woodcut engraving
/// portrait; Phase 4 swaps the implementation to a Rive rig without changing callers.
public struct AvatarView: View {
  public let look: CandidateLook
  public let shoutTriggerCount: Int

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(look: CandidateLook, shoutTriggerCount: Int = 0) {
    self.look = look
    self.shoutTriggerCount = shoutTriggerCount
  }

  public var body: some View {
    let arch = ArchVignetteShape()

    Canvas { context, size in
      drawPortrait(in: &context, size: size)
    }
    .aspectRatio(0.84, contentMode: .fit)
    .background(NewsprintTokens.Colors.paperInset, in: arch)
    .clipShape(arch)
    .overlay {
      arch
        .inset(by: NewsprintTokens.Spacing.xs)
        .stroke(NewsprintTokens.Colors.rule, lineWidth: NewsprintTokens.Border.hairline)
    }
    .overlay {
      arch
        .stroke(NewsprintTokens.Colors.ink, lineWidth: NewsprintTokens.Border.rule)
    }
    .scaleEffect(reduceMotion ? 1.0 : (shoutTriggerCount.isMultiple(of: 2) ? 1.0 : 1.02))
    .animation(reduceMotion ? nil : .snappy(duration: 0.16), value: shoutTriggerCount)
    .accessibilityElement(children: .combine)
    .accessibilityLabel(accessibilityDescription)
  }

  // MARK: - Woodcut Portrait Rendering

  private func drawPortrait(in context: inout GraphicsContext, size: CGSize) {
    let w = size.width
    let h = size.height

    drawEngravingHatch(in: &context, width: w, height: h)
    drawBustAndCollar(in: &context, width: w, height: h)
    drawAppendageAccent(in: &context, width: w, height: h)
    drawHead(in: &context, width: w, height: h)
    drawEyes(in: &context, width: w, height: h)
    drawHat(in: &context, width: w, height: h)
  }

  private func drawEngravingHatch(
    in context: inout GraphicsContext,
    width w: CGFloat,
    height h: CGFloat
  ) {
    var hatch = Path()
    let step: CGFloat = max(3.5, h / 38.0)
    var y: CGFloat = step
    while y < h {
      hatch.move(to: CGPoint(x: 0, y: y))
      hatch.addLine(to: CGPoint(x: w, y: y))
      y += step
    }
    context.stroke(
      hatch,
      with: .color(NewsprintTokens.Colors.hatch),
      lineWidth: 0.8
    )

    // Subtle upper arch cross-hatch for engraved depth.
    var cross = Path()
    let archBand = h * 0.28
    var x: CGFloat = -archBand
    while x < w + archBand {
      cross.move(to: CGPoint(x: x, y: 0))
      cross.addLine(to: CGPoint(x: x + archBand, y: archBand))
      x += step * 2.2
    }
    context.stroke(
      cross,
      with: .color(NewsprintTokens.Colors.hatch),
      lineWidth: 0.6
    )
  }

  private func drawBustAndCollar(
    in context: inout GraphicsContext,
    width w: CGFloat,
    height h: CGFloat
  ) {
    let ink = GraphicsContext.Shading.color(NewsprintTokens.Colors.ink)
    let paper = GraphicsContext.Shading.color(NewsprintTokens.Colors.paperElevated)

    // Tailored 1920s coat shoulders.
    var shoulders = Path()
    shoulders.move(to: CGPoint(x: w * 0.08, y: h * 1.02))
    shoulders.addQuadCurve(
      to: CGPoint(x: w * 0.34, y: h * 0.74),
      control: CGPoint(x: w * 0.14, y: h * 0.78)
    )
    shoulders.addLine(to: CGPoint(x: w * 0.66, y: h * 0.74))
    shoulders.addQuadCurve(
      to: CGPoint(x: w * 0.92, y: h * 1.02),
      control: CGPoint(x: w * 0.86, y: h * 0.78)
    )
    shoulders.closeSubpath()
    context.fill(shoulders, with: ink)

    // Starched winged shirt front (V-neck).
    var shirt = Path()
    shirt.move(to: CGPoint(x: w * 0.38, y: h * 0.73))
    shirt.addLine(to: CGPoint(x: w * 0.50, y: h * 0.96))
    shirt.addLine(to: CGPoint(x: w * 0.62, y: h * 0.73))
    shirt.closeSubpath()
    context.fill(shirt, with: paper)
    context.stroke(shirt, with: ink, lineWidth: 1.4)

    // Lapel highlight strokes.
    var lapels = Path()
    lapels.move(to: CGPoint(x: w * 0.31, y: h * 0.76))
    lapels.addLine(to: CGPoint(x: w * 0.44, y: h * 0.96))
    lapels.move(to: CGPoint(x: w * 0.69, y: h * 0.76))
    lapels.addLine(to: CGPoint(x: w * 0.56, y: h * 0.96))
    context.stroke(lapels, with: paper, lineWidth: 1.0)

    // Bowtie / cravat knot.
    var tie = Path()
    tie.move(to: CGPoint(x: w * 0.43, y: h * 0.81))
    tie.addLine(to: CGPoint(x: w * 0.57, y: h * 0.86))
    tie.addLine(to: CGPoint(x: w * 0.57, y: h * 0.81))
    tie.addLine(to: CGPoint(x: w * 0.43, y: h * 0.86))
    tie.closeSubpath()
    context.fill(tie, with: ink)
  }

  private func drawAppendageAccent(
    in context: inout GraphicsContext,
    width w: CGFloat,
    height h: CGFloat
  ) {
    let ink = GraphicsContext.Shading.color(NewsprintTokens.Colors.ink)
    let paper = GraphicsContext.Shading.color(NewsprintTokens.Colors.paperElevated)

    switch look.appendage {
    case "tentacles":
      var curl = Path()
      curl.move(to: CGPoint(x: w * 0.22, y: h * 0.82))
      curl.addCurve(
        to: CGPoint(x: w * 0.14, y: h * 0.68),
        control1: CGPoint(x: w * 0.10, y: h * 0.80),
        control2: CGPoint(x: w * 0.08, y: h * 0.71)
      )
      curl.move(to: CGPoint(x: w * 0.78, y: h * 0.82))
      curl.addCurve(
        to: CGPoint(x: w * 0.86, y: h * 0.68),
        control1: CGPoint(x: w * 0.90, y: h * 0.80),
        control2: CGPoint(x: w * 0.92, y: h * 0.71)
      )
      context.stroke(
        curl,
        with: ink,
        style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
      )
    case "claws":
      var claws = Path()
      for offset in [-0.03, 0.0, 0.03] {
        claws.move(to: CGPoint(x: w * (0.24 + offset), y: h * 0.86))
        claws.addQuadCurve(
          to: CGPoint(x: w * (0.26 + offset), y: h * 0.79),
          control: CGPoint(x: w * (0.22 + offset), y: h * 0.81)
        )
      }
      context.stroke(
        claws,
        with: paper,
        style: StrokeStyle(lineWidth: 1.3, lineCap: .round)
      )
    case "mechanical":
      let gearRect = CGRect(x: w * 0.72, y: h * 0.82, width: w * 0.10, height: w * 0.10)
      context.stroke(Path(ellipseIn: gearRect), with: paper, lineWidth: 1.2)
    default:
      var clasp = Path()
      clasp.move(to: CGPoint(x: w * 0.22, y: h * 0.86))
      clasp.addLine(to: CGPoint(x: w * 0.28, y: h * 0.86))
      context.stroke(clasp, with: paper, lineWidth: 1.6)
    }
  }

  private func drawHead(
    in context: inout GraphicsContext,
    width w: CGFloat,
    height h: CGFloat
  ) {
    switch look.head {
    case "boar":
      drawBoarHead(in: &context, width: w, height: h)
    case "vulture":
      drawVultureHead(in: &context, width: w, height: h)
    case "octopus":
      drawOctopusHead(in: &context, width: w, height: h)
    case "elephant":
      drawElephantHead(in: &context, width: w, height: h)
    default:
      drawBoarHead(in: &context, width: w, height: h)
    }
  }

  private func drawBoarHead(
    in context: inout GraphicsContext,
    width w: CGFloat,
    height h: CGFloat
  ) {
    let ink = GraphicsContext.Shading.color(NewsprintTokens.Colors.ink)
    let paper = GraphicsContext.Shading.color(NewsprintTokens.Colors.paperElevated)

    // Pointed tufted boar ears.
    var ears = Path()
    ears.move(to: CGPoint(x: w * 0.27, y: h * 0.44))
    ears.addLine(to: CGPoint(x: w * 0.16, y: h * 0.34))
    ears.addLine(to: CGPoint(x: w * 0.32, y: h * 0.36))
    ears.closeSubpath()

    ears.move(to: CGPoint(x: w * 0.73, y: h * 0.44))
    ears.addLine(to: CGPoint(x: w * 0.84, y: h * 0.34))
    ears.addLine(to: CGPoint(x: w * 0.68, y: h * 0.36))
    ears.closeSubpath()
    context.fill(ears, with: paper)
    context.stroke(ears, with: ink, lineWidth: 2.0)

    // Broad bristled head and jowls.
    var head = Path()
    head.move(to: CGPoint(x: w * 0.25, y: h * 0.44))
    head.addQuadCurve(
      to: CGPoint(x: w * 0.50, y: h * 0.34),
      control: CGPoint(x: w * 0.32, y: h * 0.34)
    )
    head.addQuadCurve(
      to: CGPoint(x: w * 0.75, y: h * 0.44),
      control: CGPoint(x: w * 0.68, y: h * 0.34)
    )
    head.addCurve(
      to: CGPoint(x: w * 0.72, y: h * 0.68),
      control1: CGPoint(x: w * 0.81, y: h * 0.54),
      control2: CGPoint(x: w * 0.79, y: h * 0.63)
    )
    head.addQuadCurve(
      to: CGPoint(x: w * 0.28, y: h * 0.68),
      control: CGPoint(x: w * 0.50, y: h * 0.78)
    )
    head.addCurve(
      to: CGPoint(x: w * 0.25, y: h * 0.44),
      control1: CGPoint(x: w * 0.21, y: h * 0.63),
      control2: CGPoint(x: w * 0.19, y: h * 0.54)
    )
    head.closeSubpath()
    context.fill(head, with: paper)
    context.stroke(head, with: ink, lineWidth: 2.2)

    // Cheek engraving hatch lines.
    var cheekHatch = Path()
    for i in 0..<3 {
      let y = h * (0.55 + Double(i) * 0.032)
      cheekHatch.move(to: CGPoint(x: w * 0.24, y: y))
      cheekHatch.addLine(to: CGPoint(x: w * 0.32, y: y + 2))
      cheekHatch.move(to: CGPoint(x: w * 0.76, y: y))
      cheekHatch.addLine(to: CGPoint(x: w * 0.68, y: y + 2))
    }
    context.stroke(cheekHatch, with: ink, lineWidth: 1.0)

    // Prominent flat boar snout.
    let snoutRect = CGRect(x: w * 0.36, y: h * 0.55, width: w * 0.28, height: h * 0.13)
    let snout = Path(ellipseIn: snoutRect)
    context.fill(snout, with: paper)
    context.stroke(snout, with: ink, lineWidth: 2.0)

    // Twin nostrils.
    let leftNostril = Path(
      ellipseIn: CGRect(x: w * 0.42, y: h * 0.59, width: w * 0.055, height: h * 0.045)
    )
    let rightNostril = Path(
      ellipseIn: CGRect(x: w * 0.525, y: h * 0.59, width: w * 0.055, height: h * 0.045)
    )
    context.fill(leftNostril, with: ink)
    context.fill(rightNostril, with: ink)

    // Twin upward-curving ivory tusks.
    var tusks = Path()
    tusks.move(to: CGPoint(x: w * 0.36, y: h * 0.65))
    tusks.addQuadCurve(
      to: CGPoint(x: w * 0.23, y: h * 0.55),
      control: CGPoint(x: w * 0.26, y: h * 0.66)
    )
    tusks.addQuadCurve(
      to: CGPoint(x: w * 0.38, y: h * 0.61),
      control: CGPoint(x: w * 0.30, y: h * 0.61)
    )
    tusks.closeSubpath()

    tusks.move(to: CGPoint(x: w * 0.64, y: h * 0.65))
    tusks.addQuadCurve(
      to: CGPoint(x: w * 0.77, y: h * 0.55),
      control: CGPoint(x: w * 0.74, y: h * 0.66)
    )
    tusks.addQuadCurve(
      to: CGPoint(x: w * 0.62, y: h * 0.61),
      control: CGPoint(x: w * 0.70, y: h * 0.61)
    )
    tusks.closeSubpath()
    context.fill(tusks, with: paper)
    context.stroke(tusks, with: ink, lineWidth: 1.8)
  }

  private func drawVultureHead(
    in context: inout GraphicsContext,
    width w: CGFloat,
    height h: CGFloat
  ) {
    let ink = GraphicsContext.Shading.color(NewsprintTokens.Colors.ink)
    let paper = GraphicsContext.Shading.color(NewsprintTokens.Colors.paperElevated)

    // Feathered neck ruff above collar.
    var ruff = Path()
    ruff.move(to: CGPoint(x: w * 0.30, y: h * 0.74))
    ruff.addLine(to: CGPoint(x: w * 0.35, y: h * 0.66))
    ruff.addLine(to: CGPoint(x: w * 0.43, y: h * 0.71))
    ruff.addLine(to: CGPoint(x: w * 0.50, y: h * 0.65))
    ruff.addLine(to: CGPoint(x: w * 0.57, y: h * 0.71))
    ruff.addLine(to: CGPoint(x: w * 0.65, y: h * 0.66))
    ruff.addLine(to: CGPoint(x: w * 0.70, y: h * 0.74))
    ruff.closeSubpath()
    context.fill(ruff, with: paper)
    context.stroke(ruff, with: ink, lineWidth: 1.6)

    // Swept-back crest feathers behind crown.
    var crest = Path()
    crest.move(to: CGPoint(x: w * 0.66, y: h * 0.40))
    crest.addLine(to: CGPoint(x: w * 0.80, y: h * 0.36))
    crest.addLine(to: CGPoint(x: w * 0.71, y: h * 0.44))
    crest.addLine(to: CGPoint(x: w * 0.82, y: h * 0.43))
    crest.addLine(to: CGPoint(x: w * 0.69, y: h * 0.50))
    crest.closeSubpath()
    context.fill(crest, with: ink)

    // Slender patrician vulture skull and neck.
    var skull = Path()
    skull.move(to: CGPoint(x: w * 0.38, y: h * 0.70))
    skull.addQuadCurve(
      to: CGPoint(x: w * 0.32, y: h * 0.45),
      control: CGPoint(x: w * 0.33, y: h * 0.58)
    )
    skull.addQuadCurve(
      to: CGPoint(x: w * 0.52, y: h * 0.34),
      control: CGPoint(x: w * 0.35, y: h * 0.35)
    )
    skull.addQuadCurve(
      to: CGPoint(x: w * 0.68, y: h * 0.48),
      control: CGPoint(x: w * 0.68, y: h * 0.36)
    )
    skull.addQuadCurve(
      to: CGPoint(x: w * 0.62, y: h * 0.70),
      control: CGPoint(x: w * 0.67, y: h * 0.60)
    )
    skull.closeSubpath()
    context.fill(skull, with: paper)
    context.stroke(skull, with: ink, lineWidth: 2.2)

    // Sharp hooked raptor beak sweeping downward-left.
    var beak = Path()
    beak.move(to: CGPoint(x: w * 0.36, y: h * 0.50))
    beak.addCurve(
      to: CGPoint(x: w * 0.17, y: h * 0.63),
      control1: CGPoint(x: w * 0.22, y: h * 0.49),
      control2: CGPoint(x: w * 0.16, y: h * 0.56)
    )
    beak.addQuadCurve(
      to: CGPoint(x: w * 0.36, y: h * 0.60),
      control: CGPoint(x: w * 0.26, y: h * 0.62)
    )
    beak.closeSubpath()
    context.fill(beak, with: paper)
    context.stroke(beak, with: ink, lineWidth: 2.1)

    // Beak ridge line and nostril slit.
    var beakDetail = Path()
    beakDetail.move(to: CGPoint(x: w * 0.34, y: h * 0.55))
    beakDetail.addQuadCurve(
      to: CGPoint(x: w * 0.21, y: h * 0.59),
      control: CGPoint(x: w * 0.26, y: h * 0.55)
    )
    context.stroke(beakDetail, with: ink, lineWidth: 1.2)
  }

  private func drawOctopusHead(
    in context: inout GraphicsContext,
    width w: CGFloat,
    height h: CGFloat
  ) {
    let ink = GraphicsContext.Shading.color(NewsprintTokens.Colors.ink)
    let paper = GraphicsContext.Shading.color(NewsprintTokens.Colors.paperElevated)

    let mantle = Path(
      ellipseIn: CGRect(x: w * 0.27, y: h * 0.34, width: w * 0.46, height: h * 0.36)
    )
    context.fill(mantle, with: paper)
    context.stroke(mantle, with: ink, lineWidth: 2.2)

    // Curling beard tentacles below jaw.
    var tentacles = Path()
    for offset in [-0.10, -0.03, 0.04, 0.11] {
      let startX = w * (0.50 + offset)
      tentacles.move(to: CGPoint(x: startX, y: h * 0.66))
      tentacles.addQuadCurve(
        to: CGPoint(x: startX + w * 0.04, y: h * 0.77),
        control: CGPoint(x: startX - w * 0.04, y: h * 0.72)
      )
    }
    context.stroke(
      tentacles,
      with: ink,
      style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
    )
  }

  private func drawElephantHead(
    in context: inout GraphicsContext,
    width w: CGFloat,
    height h: CGFloat
  ) {
    let ink = GraphicsContext.Shading.color(NewsprintTokens.Colors.ink)
    let paper = GraphicsContext.Shading.color(NewsprintTokens.Colors.paperElevated)

    // Flared ears.
    let leftEar = Path(
      ellipseIn: CGRect(x: w * 0.12, y: h * 0.38, width: w * 0.24, height: h * 0.28)
    )
    let rightEar = Path(
      ellipseIn: CGRect(x: w * 0.64, y: h * 0.38, width: w * 0.24, height: h * 0.28)
    )
    context.fill(leftEar, with: paper)
    context.stroke(leftEar, with: ink, lineWidth: 2.0)
    context.fill(rightEar, with: paper)
    context.stroke(rightEar, with: ink, lineWidth: 2.0)

    let head = Path(
      ellipseIn: CGRect(x: w * 0.30, y: h * 0.35, width: w * 0.40, height: h * 0.34)
    )
    context.fill(head, with: paper)
    context.stroke(head, with: ink, lineWidth: 2.2)

    // Curved trunk.
    var trunk = Path()
    trunk.move(to: CGPoint(x: w * 0.46, y: h * 0.56))
    trunk.addCurve(
      to: CGPoint(x: w * 0.58, y: h * 0.76),
      control1: CGPoint(x: w * 0.44, y: h * 0.68),
      control2: CGPoint(x: w * 0.50, y: h * 0.76)
    )
    context.stroke(
      trunk,
      with: ink,
      style: StrokeStyle(lineWidth: 6.0, lineCap: .round)
    )
  }

  private func drawEyes(
    in context: inout GraphicsContext,
    width w: CGFloat,
    height h: CGFloat
  ) {
    let ink = GraphicsContext.Shading.color(NewsprintTokens.Colors.ink)
    let paper = GraphicsContext.Shading.color(NewsprintTokens.Colors.paperElevated)

    let leftCenter = CGPoint(x: w * 0.41, y: h * 0.47)
    let rightCenter = CGPoint(x: w * 0.59, y: h * 0.47)
    let radius = w * 0.055

    // Stern engraved eyebrows.
    var brows = Path()
    brows.move(to: CGPoint(x: leftCenter.x - radius * 1.1, y: leftCenter.y - radius * 1.4))
    brows.addLine(to: CGPoint(x: leftCenter.x + radius * 1.1, y: leftCenter.y - radius * 1.0))
    brows.move(to: CGPoint(x: rightCenter.x - radius * 1.1, y: rightCenter.y - radius * 1.0))
    brows.addLine(to: CGPoint(x: rightCenter.x + radius * 1.1, y: rightCenter.y - radius * 1.4))
    context.stroke(brows, with: ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

    switch look.eyes {
    case "monocle":
      // Left bare eye.
      context.fill(
        Path(
          ellipseIn: CGRect(
            x: leftCenter.x - radius * 0.45,
            y: leftCenter.y - radius * 0.45,
            width: radius * 0.9,
            height: radius * 0.9
          )
        ),
        with: ink
      )

      // Right monocle lens + rim + glinting reflection + dangling chain.
      let lensRect = CGRect(
        x: rightCenter.x - radius * 1.2,
        y: rightCenter.y - radius * 1.2,
        width: radius * 2.4,
        height: radius * 2.4
      )
      context.fill(Path(ellipseIn: lensRect), with: paper)
      context.stroke(Path(ellipseIn: lensRect), with: ink, lineWidth: 2.0)
      context.fill(
        Path(
          ellipseIn: CGRect(
            x: rightCenter.x - radius * 0.42,
            y: rightCenter.y - radius * 0.42,
            width: radius * 0.84,
            height: radius * 0.84
          )
        ),
        with: ink
      )

      var chain = Path()
      chain.move(to: CGPoint(x: rightCenter.x + radius * 1.15, y: rightCenter.y + radius * 0.35))
      chain.addQuadCurve(
        to: CGPoint(x: w * 0.69, y: h * 0.74),
        control: CGPoint(x: w * 0.74, y: h * 0.60)
      )
      context.stroke(
        chain,
        with: ink,
        style: StrokeStyle(lineWidth: 1.0, dash: [2, 2])
      )

    case "clockwork":
      // Clockwork toothed gear eye on left, stern eye on right.
      let gearCenter = look.head == "vulture" ? CGPoint(x: w * 0.47, y: h * 0.46) : leftCenter
      let outerR = radius * 1.35
      let innerR = radius * 0.92
      var gear = Path()
      let teeth = 8
      for i in 0..<(teeth * 2) {
        let angle = (Double(i) / Double(teeth * 2)) * .pi * 2.0
        let r = i.isMultiple(of: 2) ? outerR : innerR
        let pt = CGPoint(x: gearCenter.x + cos(angle) * r, y: gearCenter.y + sin(angle) * r)
        if i == 0 {
          gear.move(to: pt)
        } else {
          gear.addLine(to: pt)
        }
      }
      gear.closeSubpath()
      context.fill(gear, with: ink)
      context.fill(
        Path(
          ellipseIn: CGRect(
            x: gearCenter.x - radius * 0.45,
            y: gearCenter.y - radius * 0.45,
            width: radius * 0.9,
            height: radius * 0.9
          )
        ),
        with: paper
      )
      context.fill(
        Path(
          ellipseIn: CGRect(
            x: gearCenter.x - radius * 0.2,
            y: gearCenter.y - radius * 0.2,
            width: radius * 0.4,
            height: radius * 0.4
          )
        ),
        with: ink
      )

      if look.head != "vulture" {
        context.fill(
          Path(
            ellipseIn: CGRect(
              x: rightCenter.x - radius * 0.45,
              y: rightCenter.y - radius * 0.45,
              width: radius * 0.9,
              height: radius * 0.9
            )
          ),
          with: ink
        )
      }

    default:
      // Wide staring concentric eyes.
      for center in [leftCenter, rightCenter] {
        let outer = Path(
          ellipseIn: CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
          )
        )
        context.fill(outer, with: paper)
        context.stroke(outer, with: ink, lineWidth: 1.6)
        let pupil = Path(
          ellipseIn: CGRect(
            x: center.x - radius * 0.35,
            y: center.y - radius * 0.35,
            width: radius * 0.7,
            height: radius * 0.7
          )
        )
        context.fill(pupil, with: ink)
      }
    }
  }

  private func drawHat(
    in context: inout GraphicsContext,
    width w: CGFloat,
    height h: CGFloat
  ) {
    let ink = GraphicsContext.Shading.color(NewsprintTokens.Colors.ink)
    let paper = GraphicsContext.Shading.color(NewsprintTokens.Colors.paperElevated)

    switch look.hat {
    case "top_hat":
      // Flared 1920s silk stovepipe crown.
      var crown = Path()
      crown.move(to: CGPoint(x: w * 0.30, y: h * 0.11))
      crown.addLine(to: CGPoint(x: w * 0.70, y: h * 0.11))
      crown.addLine(to: CGPoint(x: w * 0.66, y: h * 0.34))
      crown.addLine(to: CGPoint(x: w * 0.34, y: h * 0.34))
      crown.closeSubpath()
      context.fill(crown, with: ink)

      // Silk highlight and hatband.
      var band = Path()
      band.move(to: CGPoint(x: w * 0.34, y: h * 0.30))
      band.addLine(to: CGPoint(x: w * 0.66, y: h * 0.30))
      context.stroke(band, with: paper, lineWidth: 2.0)

      var glint = Path()
      glint.move(to: CGPoint(x: w * 0.37, y: h * 0.14))
      glint.addLine(to: CGPoint(x: w * 0.39, y: h * 0.27))
      context.stroke(glint, with: paper, lineWidth: 1.5)

      // Curved brim.
      var brim = Path()
      brim.move(to: CGPoint(x: w * 0.20, y: h * 0.34))
      brim.addQuadCurve(
        to: CGPoint(x: w * 0.80, y: h * 0.34),
        control: CGPoint(x: w * 0.50, y: h * 0.38)
      )
      context.stroke(brim, with: ink, style: StrokeStyle(lineWidth: 4.5, lineCap: .round))

    case "bowler":
      // Classic rounded derby dome.
      var dome = Path()
      dome.move(to: CGPoint(x: w * 0.28, y: h * 0.34))
      dome.addCurve(
        to: CGPoint(x: w * 0.72, y: h * 0.34),
        control1: CGPoint(x: w * 0.28, y: h * 0.13),
        control2: CGPoint(x: w * 0.72, y: h * 0.13)
      )
      dome.closeSubpath()
      context.fill(dome, with: ink)

      // Ribbon band and highlight arc.
      var ribbon = Path()
      ribbon.move(to: CGPoint(x: w * 0.29, y: h * 0.31))
      ribbon.addLine(to: CGPoint(x: w * 0.71, y: h * 0.31))
      context.stroke(ribbon, with: paper, lineWidth: 1.8)

      var highlight = Path()
      highlight.move(to: CGPoint(x: w * 0.36, y: h * 0.25))
      highlight.addQuadCurve(
        to: CGPoint(x: w * 0.48, y: h * 0.19),
        control: CGPoint(x: w * 0.39, y: h * 0.20)
      )
      context.stroke(highlight, with: paper, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))

      // Upturned derby brim.
      var brim = Path()
      brim.move(to: CGPoint(x: w * 0.20, y: h * 0.32))
      brim.addQuadCurve(
        to: CGPoint(x: w * 0.50, y: h * 0.35),
        control: CGPoint(x: w * 0.32, y: h * 0.36)
      )
      brim.addQuadCurve(
        to: CGPoint(x: w * 0.80, y: h * 0.32),
        control: CGPoint(x: w * 0.68, y: h * 0.36)
      )
      context.stroke(brim, with: ink, style: StrokeStyle(lineWidth: 4.0, lineCap: .round))

    default:
      // 1920s slicked side-part hair contour.
      var hair = Path()
      hair.move(to: CGPoint(x: w * 0.27, y: h * 0.39))
      hair.addQuadCurve(
        to: CGPoint(x: w * 0.73, y: h * 0.39),
        control: CGPoint(x: w * 0.50, y: h * 0.24)
      )
      hair.addQuadCurve(
        to: CGPoint(x: w * 0.27, y: h * 0.39),
        control: CGPoint(x: w * 0.50, y: h * 0.33)
      )
      hair.closeSubpath()
      context.fill(hair, with: ink)

      var partLine = Path()
      partLine.move(to: CGPoint(x: w * 0.38, y: h * 0.31))
      partLine.addLine(to: CGPoint(x: w * 0.44, y: h * 0.35))
      context.stroke(partLine, with: paper, lineWidth: 1.3)
    }
  }

  // MARK: - Accessibility

  private func formattedPart(_ raw: String) -> String {
    raw.replacingOccurrences(of: "_", with: " ").capitalized
  }

  private var accessibilityDescription: String {
    let head = formattedPart(look.head)
    let hat = formattedPart(look.hat)
    let eyes = formattedPart(look.eyes)
    let appendage = formattedPart(look.appendage)
    return "Candidate avatar: \(head) wearing \(hat), \(eyes) eyes, \(appendage)"
  }
}

/// Classic arched newspaper woodcut portrait frame.
private nonisolated struct ArchVignetteShape: InsettableShape {
  var insetAmount: CGFloat = 0

  func inset(by amount: CGFloat) -> ArchVignetteShape {
    var copy = self
    copy.insetAmount += amount
    return copy
  }

  func path(in rect: CGRect) -> Path {
    let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
    guard r.width > 0, r.height > 0 else { return Path() }

    let archRadius = min(r.width * 0.5, r.height * 0.46)
    var path = Path()
    path.move(to: CGPoint(x: r.minX, y: r.maxY))
    path.addLine(to: CGPoint(x: r.minX, y: r.minY + archRadius))
    path.addArc(
      center: CGPoint(x: r.midX, y: r.minY + archRadius),
      radius: archRadius,
      startAngle: .degrees(180),
      endAngle: .degrees(0),
      clockwise: false
    )
    path.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
    path.closeSubpath()
    return path
  }
}
