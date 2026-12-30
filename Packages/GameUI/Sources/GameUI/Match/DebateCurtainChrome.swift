import GameCore
import SwiftUI

/// Unified typographic hierarchy shared across Debate prompt, rebuttal, loyalty seal, and hint widgets.
/// Scales cohesively as one editorial broadsheet family instead of ad-hoc per-widget font sizes.
public nonisolated struct UnifiedDebateTypeScale: Equatable, Sendable {
  public let promptFont: Font
  public let rebuttalFont: Font
  public let stampFont: Font
  public let hintFont: Font
  public let dynamicTypeCap: DynamicTypeSize
  public let promptSlotHeight: CGFloat
  public let rebuttalSlotHeight: CGFloat

  public static func resolve(isCompactSE: Bool, isRegular: Bool) -> UnifiedDebateTypeScale {
    if isRegular {
      return UnifiedDebateTypeScale(
        promptFont: .system(.title3, design: .serif, weight: .bold),
        rebuttalFont: .system(.body, design: .serif, weight: .semibold),
        stampFont: .system(.caption2, design: .serif, weight: .bold),
        hintFont: .system(.caption, design: .default, weight: .medium),
        dynamicTypeCap: .xLarge,
        promptSlotHeight: 46,
        rebuttalSlotHeight: 50
      )
    }
    if isCompactSE {
      return UnifiedDebateTypeScale(
        promptFont: .system(.subheadline, design: .serif, weight: .bold),
        rebuttalFont: .system(.footnote, design: .serif, weight: .semibold),
        stampFont: .system(.caption2, design: .serif, weight: .bold),
        hintFont: .system(.caption2, design: .default, weight: .medium),
        dynamicTypeCap: .large,
        promptSlotHeight: 44,
        rebuttalSlotHeight: 44
      )
    }
    return UnifiedDebateTypeScale(
      promptFont: .system(.headline, design: .serif, weight: .bold),
      rebuttalFont: .system(.subheadline, design: .serif, weight: .semibold),
      stampFont: .system(.caption2, design: .serif, weight: .bold),
      hintFont: .system(.caption, design: .default, weight: .medium),
      dynamicTypeCap: .xLarge,
      promptSlotHeight: 48,
      rebuttalSlotHeight: 48
    )
  }
}

/// Scalloped 1920s theater pelmet arch curve for the top edge of a rising lower debate curtain.
nonisolated struct ScallopedCurtainTopShape: Shape {
  let archLift: CGFloat
  let scallopDepth: CGFloat
  let scallopCount: Int

  init(archLift: CGFloat = 12, scallopDepth: CGFloat = 5, scallopCount: Int = 7) {
    self.archLift = archLift
    self.scallopDepth = scallopDepth
    self.scallopCount = max(3, scallopCount)
  }

  func path(in rect: CGRect) -> Path {
    var path = Path()
    let step = rect.width / CGFloat(scallopCount)
    let cornerY = rect.minY + archLift

    path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
    path.addLine(to: CGPoint(x: rect.minX, y: cornerY))

    for i in 0..<scallopCount {
      let x0 = rect.minX + CGFloat(i) * step
      let x1 = x0 + step
      let midX = (x0 + x1) * 0.5
      let t0 = CGFloat(i) / CGFloat(scallopCount)
      let t1 = CGFloat(i + 1) / CGFloat(scallopCount)
      let tMid = (t0 + t1) * 0.5
      let y0 = cornerY - sin(t0 * .pi) * archLift
      let y1 = cornerY - sin(t1 * .pi) * archLift
      let yCtrl = cornerY - sin(tMid * .pi) * archLift + scallopDepth

      if i == 0 {
        path.addLine(to: CGPoint(x: x0, y: y0))
      }
      path.addQuadCurve(to: CGPoint(x: x1, y: y1), control: CGPoint(x: midX, y: yCtrl))
    }

    path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
    path.closeSubpath()
    return path
  }
}

/// Scalloped bottom fringe for a top proscenium theater curtain.
nonisolated struct ScallopedValanceBottomShape: Shape {
  let scallopDepth: CGFloat
  let scallopCount: Int

  init(scallopDepth: CGFloat = 6, scallopCount: Int = 7) {
    self.scallopDepth = scallopDepth
    self.scallopCount = max(3, scallopCount)
  }

  func path(in rect: CGRect) -> Path {
    var path = Path()
    let step = rect.width / CGFloat(scallopCount)
    let baseY = rect.maxY - scallopDepth

    path.move(to: CGPoint(x: rect.minX, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX, y: baseY))

    for i in stride(from: scallopCount - 1, through: 0, by: -1) {
      let xRight = rect.minX + CGFloat(i + 1) * step
      let xLeft = rect.minX + CGFloat(i) * step
      let midX = (xLeft + xRight) * 0.5
      path.addQuadCurve(
        to: CGPoint(x: xLeft, y: baseY),
        control: CGPoint(x: midX, y: rect.maxY + scallopDepth * 0.45)
      )
    }

    path.closeSubpath()
    return path
  }
}

/// 1920s Art Deco notched-corner vaudeville theater placard sign.
nonisolated struct NotchedPlacardShape: Shape {
  let notch: CGFloat

  init(notch: CGFloat = 10) {
    self.notch = notch
  }

  func path(in rect: CGRect) -> Path {
    let n = min(notch, min(rect.width, rect.height) * 0.25)
    var p = Path()
    p.move(to: CGPoint(x: rect.minX + n, y: rect.minY))
    p.addLine(to: CGPoint(x: rect.maxX - n, y: rect.minY))
    p.addQuadCurve(
      to: CGPoint(x: rect.maxX, y: rect.minY + n),
      control: CGPoint(x: rect.maxX - n * 0.7, y: rect.minY + n * 0.7)
    )
    p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - n))
    p.addQuadCurve(
      to: CGPoint(x: rect.maxX - n, y: rect.maxY),
      control: CGPoint(x: rect.maxX - n * 0.7, y: rect.maxY - n * 0.7)
    )
    p.addLine(to: CGPoint(x: rect.minX + n, y: rect.maxY))
    p.addQuadCurve(
      to: CGPoint(x: rect.minX, y: rect.maxY - n),
      control: CGPoint(x: rect.minX + n * 0.7, y: rect.maxY - n * 0.7)
    )
    p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + n))
    p.addQuadCurve(
      to: CGPoint(x: rect.minX + n, y: rect.minY),
      control: CGPoint(x: rect.minX + n * 0.7, y: rect.minY + n * 0.7)
    )
    p.closeSubpath()
    return p
  }
}

/// 1920s swallowtail ribbon marquee banner shape with gentle arched theater crown and notched ends.
nonisolated struct SwallowtailBannerShape: Shape {
  let tailDepth: CGFloat
  let crownLift: CGFloat

  init(tailDepth: CGFloat = 14, crownLift: CGFloat = 6) {
    self.tailDepth = tailDepth
    self.crownLift = crownLift
  }

  func path(in rect: CGRect) -> Path {
    let t = min(tailDepth, rect.width * 0.08)
    let midY = rect.midY
    var p = Path()
    // Top gently arched crown
    p.move(to: CGPoint(x: rect.minX, y: rect.minY + crownLift))
    p.addQuadCurve(
      to: CGPoint(x: rect.maxX, y: rect.minY + crownLift),
      control: CGPoint(x: rect.midX, y: rect.minY - crownLift * 0.5)
    )
    // Right swallowtail V-notch
    p.addLine(to: CGPoint(x: rect.maxX - t, y: midY))
    p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - crownLift * 0.4))
    // Bottom gently curved edge
    p.addQuadCurve(
      to: CGPoint(x: rect.minX, y: rect.maxY - crownLift * 0.4),
      control: CGPoint(x: rect.midX, y: rect.maxY + crownLift * 0.6)
    )
    // Left swallowtail V-notch
    p.addLine(to: CGPoint(x: rect.minX + t, y: midY))
    p.closeSubpath()
    return p
  }
}

/// Top scalloped metallic brass trim cord with miniature tassels at each swag crest.
struct CurtainPelmetTrimOverlay: View {
  let palette: DebateCurtainPalette
  let archLift: CGFloat
  let scallopDepth: CGFloat
  let scallopCount: Int

  init(
    palette: DebateCurtainPalette,
    archLift: CGFloat = 12,
    scallopDepth: CGFloat = 5,
    scallopCount: Int = 7
  ) {
    self.palette = palette
    self.archLift = archLift
    self.scallopDepth = scallopDepth
    self.scallopCount = scallopCount
  }

  var body: some View {
    Canvas { ctx, size in
      let step = size.width / CGFloat(scallopCount)
      let cornerY = archLift
      var cord = Path()
      var innerFiligree = Path()

      for i in 0..<scallopCount {
        let x0 = CGFloat(i) * step
        let x1 = x0 + step
        let midX = (x0 + x1) * 0.5
        let t0 = CGFloat(i) / CGFloat(scallopCount)
        let t1 = CGFloat(i + 1) / CGFloat(scallopCount)
        let tMid = (t0 + t1) * 0.5
        let y0 = cornerY - sin(t0 * .pi) * archLift
        let y1 = cornerY - sin(t1 * .pi) * archLift
        let yCtrl = cornerY - sin(tMid * .pi) * archLift + scallopDepth

        if i == 0 {
          cord.move(to: CGPoint(x: x0, y: y0))
          innerFiligree.move(to: CGPoint(x: x0, y: y0 + 5))
        }
        cord.addQuadCurve(to: CGPoint(x: x1, y: y1), control: CGPoint(x: midX, y: yCtrl))
        innerFiligree.addQuadCurve(
          to: CGPoint(x: x1, y: y1 + 5),
          control: CGPoint(x: midX, y: yCtrl + 5)
        )

        if i > 0 {
          let pinRect = CGRect(x: x0 - 2.5, y: y0 - 2.5, width: 5, height: 5)
          ctx.fill(
            Path(ellipseIn: pinRect),
            with: .color(palette.isDarkFabric ? palette.trimBright : palette.trimMid)
          )
          var drop = Path()
          drop.move(to: CGPoint(x: x0, y: y0 + 2.5))
          drop.addLine(to: CGPoint(x: x0, y: y0 + 9.5))
          ctx.stroke(
            drop,
            with: .color(
              (palette.isDarkFabric ? palette.trimBright : palette.trimDeep).opacity(0.75)
            ),
            lineWidth: 1.2
          )
          let bead = CGRect(x: x0 - 1.8, y: y0 + 8.5, width: 3.6, height: 3.6)
          ctx.fill(
            Path(ellipseIn: bead),
            with: .color(palette.isDarkFabric ? palette.trimBright : palette.trimMid)
          )
        }
      }

      let metallic = GraphicsContext.Shading.linearGradient(
        Gradient(colors: [
          palette.trimDeep,
          palette.trimBright,
          palette.trimMid,
          palette.trimBright,
          palette.trimDeep,
        ]),
        startPoint: CGPoint(x: 0, y: 0),
        endPoint: CGPoint(x: size.width, y: 0)
      )

      ctx.stroke(cord, with: metallic, style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
      ctx.stroke(
        innerFiligree,
        with: .color(
          (palette.isDarkFabric ? palette.trimBright : palette.trimDeep)
            .opacity(palette.isDarkFabric ? 0.55 : 0.45)
        ),
        lineWidth: 0.9
      )
    }
    .allowsHitTesting(false)
  }
}

/// Bottom scalloped brass fringe & hanging tassels along the underside of the top proscenium curtain.
struct TopValanceFringeOverlay: View {
  let palette: DebateCurtainPalette
  let scallopDepth: CGFloat
  let scallopCount: Int

  init(palette: DebateCurtainPalette, scallopDepth: CGFloat = 6, scallopCount: Int = 7) {
    self.palette = palette
    self.scallopDepth = scallopDepth
    self.scallopCount = scallopCount
  }

  var body: some View {
    Canvas { ctx, size in
      let step = size.width / CGFloat(scallopCount)
      let baseY = size.height - scallopDepth
      var fringe = Path()
      var innerTrim = Path()

      for i in 0..<scallopCount {
        let xLeft = CGFloat(i) * step
        let xRight = xLeft + step
        let midX = (xLeft + xRight) * 0.5

        if i == 0 {
          fringe.move(to: CGPoint(x: xLeft, y: baseY))
          innerTrim.move(to: CGPoint(x: xLeft, y: baseY - 4.5))
        }
        fringe.addQuadCurve(
          to: CGPoint(x: xRight, y: baseY),
          control: CGPoint(x: midX, y: size.height + scallopDepth * 0.45)
        )
        innerTrim.addQuadCurve(
          to: CGPoint(x: xRight, y: baseY - 4.5),
          control: CGPoint(x: midX, y: size.height + scallopDepth * 0.45 - 4.5)
        )

        if i > 0 {
          let pin = CGRect(x: xLeft - 2.3, y: baseY - 2.3, width: 4.6, height: 4.6)
          ctx.fill(
            Path(ellipseIn: pin),
            with: .color(palette.isDarkFabric ? palette.trimBright : palette.trimMid)
          )
          var tassel = Path()
          tassel.move(to: CGPoint(x: xLeft, y: baseY + 2))
          tassel.addLine(to: CGPoint(x: xLeft, y: baseY + 6.5))
          ctx.stroke(
            tassel,
            with: .color(
              (palette.isDarkFabric ? palette.trimBright : palette.trimDeep).opacity(0.75)
            ),
            lineWidth: 1.1
          )
        }
      }

      let metallic = GraphicsContext.Shading.linearGradient(
        Gradient(colors: [
          palette.trimDeep,
          palette.trimBright,
          palette.trimMid,
          palette.trimBright,
          palette.trimDeep,
        ]),
        startPoint: CGPoint(x: 0, y: 0),
        endPoint: CGPoint(x: size.width, y: 0)
      )
      ctx.stroke(fringe, with: metallic, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
      ctx.stroke(
        innerTrim,
        with: .color(
          (palette.isDarkFabric ? palette.trimBright : palette.trimDeep).opacity(0.45)
        ),
        lineWidth: 0.85
      )
    }
    .allowsHitTesting(false)
  }
}

/// Hand-inked 1920s broadsheet paper/velvet rule & Art Deco corner bracket overlay
/// (replaces synthetic 3D cylinder pleat gradients across top banners and the orchestra apron deck).
struct BroadsheetStagecraftOverlay: View {
  let palette: DebateCurtainPalette
  let inset: CGFloat
  let showCornerBrackets: Bool

  init(
    palette: DebateCurtainPalette,
    inset: CGFloat = 8,
    showCornerBrackets: Bool = true
  ) {
    self.palette = palette
    self.inset = inset
    self.showCornerBrackets = showCornerBrackets
  }

  var body: some View {
    Canvas { ctx, size in
      let ruleColor = (palette.isDarkFabric ? palette.trimBright : palette.trimDeep)
        .opacity(palette.isDarkFabric ? 0.34 : 0.24)
      let rect = CGRect(
        x: inset,
        y: inset,
        width: max(0, size.width - inset * 2),
        height: max(0, size.height - inset * 2)
      )
      guard rect.width > 16, rect.height > 12 else { return }

      // Subtle inner broadsheet side rules
      var sides = Path()
      sides.move(to: CGPoint(x: rect.minX, y: rect.minY))
      sides.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
      sides.move(to: CGPoint(x: rect.maxX, y: rect.minY))
      sides.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
      ctx.stroke(sides, with: .color(ruleColor), lineWidth: 0.85)

      if showCornerBrackets {
        let arm: CGFloat = 11
        let bracketColor = (palette.isDarkFabric ? palette.trimBright : palette.trimMid)
          .opacity(palette.isDarkFabric ? 0.72 : 0.65)
        var brackets = Path()
        // Top-left
        brackets.move(to: CGPoint(x: rect.minX, y: rect.minY + arm))
        brackets.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        brackets.addLine(to: CGPoint(x: rect.minX + arm, y: rect.minY))
        // Top-right
        brackets.move(to: CGPoint(x: rect.maxX - arm, y: rect.minY))
        brackets.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        brackets.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + arm))
        ctx.stroke(
          brackets,
          with: .color(bracketColor),
          style: StrokeStyle(lineWidth: 1.5, lineCap: .square)
        )

        // Miniature brass corner diamonds
        for pt in [
          CGPoint(x: rect.minX + 4.5, y: rect.minY + 4.5),
          CGPoint(x: rect.maxX - 4.5, y: rect.minY + 4.5),
        ] {
          var diamond = Path()
          diamond.move(to: CGPoint(x: pt.x, y: pt.y - 2.3))
          diamond.addLine(to: CGPoint(x: pt.x + 2.3, y: pt.y))
          diamond.addLine(to: CGPoint(x: pt.x, y: pt.y + 2.3))
          diamond.addLine(to: CGPoint(x: pt.x - 2.3, y: pt.y))
          diamond.closeSubpath()
          ctx.fill(diamond, with: .color(bracketColor))
        }
      }
    }
    .allowsHitTesting(false)
  }
}

/// Tucked-below, flat-beveled 1920s Orchestra-Pit / Playbill Apron Deck.
/// Sits cleanly beneath both candidates and their podiums with a flat horizontal engraved brass
/// double-rule, Art Deco corner brackets, cotton-grain translucency, and zero upward arch clipping.
struct TheaterCurtainSurface: View {
  let arena: DebateArenaMetrics
  let bottomSafeInset: CGFloat
  let shadowOpacity: Double

  @Environment(\.surrealpolitikTheme) private var theme

  var body: some View {
    let palette = arena.curtainPalette
    let deckShape = Rectangle()

    ZStack(alignment: .top) {
      if arena.trayUsesMaterialBlur && arena.trayMaterialOpacity > 0 {
        deckShape
          .fill(palette.isDarkFabric ? .thinMaterial : .ultraThinMaterial)
          .opacity(arena.trayMaterialOpacity)
          .shadow(color: .black.opacity(shadowOpacity), radius: 12, y: -3)
      }

      deckShape
        .fill(
          LinearGradient(
            colors: [
              palette.fabricBase.opacity(min(0.96, arena.trayBackgroundOpacity + 0.08)),
              palette.fabricDeep.opacity(min(0.98, arena.trayBackgroundOpacity + 0.12)),
            ],
            startPoint: .top,
            endPoint: .bottom
          )
        )
        .shadow(
          color: .black.opacity(
            arena.trayUsesMaterialBlur && arena.trayMaterialOpacity > 0 ? 0 : shadowOpacity
          ),
          radius: 12,
          y: -3
        )

      if let grain = StageArtAsset.image(for: .cottonPaperGrain) {
        Image(uiImage: grain)
          .resizable(resizingMode: .tile)
          .opacity(palette.isDarkFabric ? 0.09 : theme.palette.paperGrainOpacity * 0.65)
          .allowsHitTesting(false)
      }

      BroadsheetStagecraftOverlay(
        palette: palette,
        inset: 7,
        showCornerBrackets: true
      )

      // Flat engraved brass double-rule along the top bevel of the Orchestra-Pit Apron Deck
      VStack(spacing: 2.5) {
        Rectangle()
          .fill(
            LinearGradient(
              colors: [
                palette.trimDeep,
                palette.trimBright,
                palette.trimMid,
                palette.trimBright,
                palette.trimDeep,
              ],
              startPoint: .leading,
              endPoint: .trailing
            )
          )
          .frame(height: 2.2)

        Rectangle()
          .fill(
            (palette.isDarkFabric ? palette.trimBright : palette.trimDeep)
              .opacity(palette.isDarkFabric ? 0.48 : 0.36)
          )
          .frame(height: 0.9)
      }
      .allowsHitTesting(false)
    }
    .padding(.bottom, -(bottomSafeInset + 4))
    .ignoresSafeArea(edges: .bottom)
  }
}

/// Unfurling hand-inked 1920s Expanding Playbill Banner suspended directly beneath `PlaybillMarqueeHeader`.
struct ExpandingPlaybillBannerView: View {
  let promptHeadline: String
  let palette: DebateCurtainPalette
  let typeScale: UnifiedDebateTypeScale
  let isCompactSE: Bool
  let isRegular: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  var body: some View {
    let bannerShape = UnevenRoundedRectangle(
      topLeadingRadius: 0,
      bottomLeadingRadius: 12,
      bottomTrailingRadius: 12,
      topTrailingRadius: 0
    )

    VStack(spacing: isCompactSE ? 4 : 6) {
      ArtDecoDiamondRule(
        color: (palette.isDarkFabric ? palette.trimBright : palette.trimMid).opacity(0.78)
      )
      .frame(maxWidth: 320)
      .padding(.horizontal, 24)
      .padding(.top, isCompactSE ? 6 : 8)

      Text(promptHeadline)
        .font(typeScale.promptFont)
        .foregroundStyle(palette.inkPrimary)
        .multilineTextAlignment(.center)
        .lineLimit(3)
        .minimumScaleFactor(0.78)
        .frame(
          maxWidth: .infinity,
          minHeight: isRegular ? 34 : typeScale.promptSlotHeight,
          maxHeight: isRegular ? 52 : typeScale.promptSlotHeight + 6,
          alignment: .center
        )
        .padding(.horizontal, isCompactSE ? 16 : 22)
        .padding(.bottom, isCompactSE ? 10 : 12)
        .accessibilityIdentifier("debate.promptHeadline")
    }
    .background {
      ZStack {
        bannerShape
          .fill(
            LinearGradient(
              colors: [
                palette.fabricHighlight.opacity(0.97),
                palette.fabricBase.opacity(0.95),
              ],
              startPoint: .top,
              endPoint: .bottom
            )
          )
          .shadow(color: .black.opacity(palette.isDarkFabric ? 0.24 : 0.14), radius: 8, y: 4)

        if let grain = StageArtAsset.image(for: .cottonPaperGrain) {
          Image(uiImage: grain)
            .resizable(resizingMode: .tile)
            .opacity(palette.isDarkFabric ? 0.08 : theme.palette.paperGrainOpacity * 0.60)
            .clipShape(bannerShape)
            .allowsHitTesting(false)
        }

        BroadsheetStagecraftOverlay(
          palette: palette,
          inset: 5,
          showCornerBrackets: true
        )
        .clipShape(bannerShape)

        bannerShape
          .stroke(
            LinearGradient(
              colors: [
                palette.trimDeep,
                palette.trimBright,
                palette.trimMid,
                palette.trimBright,
                palette.trimDeep,
              ],
              startPoint: .leading,
              endPoint: .trailing
            ),
            lineWidth: 2.0
          )
      }
    }
  }
}

/// Suspends the player's equipped 1920s Debate Sign cleanly beneath `PlaybillMarqueeHeader`
/// during active turns, retracting smoothly on reveal so the candidates and proscenium shine.
struct DebateSignSuspensionView: View {
  let arena: DebateArenaMetrics
  let promptHeadline: String
  let isExpanded: Bool
  let contentMaxW: CGFloat
  let isCompactSE: Bool
  let isRegular: Bool
  let typeScale: UnifiedDebateTypeScale

  var body: some View {
    let palette = arena.curtainPalette

    Group {
      if isExpanded {
        switch arena.topPresentation {
        case .expandingCurtain:
          ExpandingPlaybillBannerView(
            promptHeadline: promptHeadline,
            palette: palette,
            typeScale: typeScale,
            isCompactSE: isCompactSE,
            isRegular: isRegular
          )
          .frame(maxWidth: min(contentMaxW, isRegular ? 540 : 356))
          .padding(.horizontal, isCompactSE ? 14 : 18)
          .transition(.move(edge: .top).combined(with: .opacity))
        case .hangingSign:
          HangingVaudevilleSignView(
            promptHeadline: promptHeadline,
            palette: palette,
            typeScale: typeScale,
            isCompactSE: isCompactSE,
            isRegular: isRegular
          )
          .frame(maxWidth: min(contentMaxW, isRegular ? 520 : 352))
          .padding(.horizontal, isCompactSE ? 18 : 22)
          .transition(.move(edge: .top).combined(with: .opacity))
        case .marqueeBanner:
          SwallowtailMarqueeBannerView(
            promptHeadline: promptHeadline,
            palette: palette,
            typeScale: typeScale,
            isCompactSE: isCompactSE,
            isRegular: isRegular
          )
          .frame(maxWidth: min(contentMaxW, isRegular ? 560 : 370))
          .padding(.horizontal, isCompactSE ? 10 : 12)
          .transition(.move(edge: .top).combined(with: .opacity))
        case .lowerCurtainOnly:
          EmptyView()
        }
      }
    }
    .dynamicTypeSize(...typeScale.dynamicTypeCap)
  }
}

/// Concept B: 1920s Vaudeville Notched-Corner Stage Placard lowered on two braided brass stage cords.
struct HangingVaudevilleSignView: View {
  let promptHeadline: String
  let palette: DebateCurtainPalette
  let typeScale: UnifiedDebateTypeScale
  let isCompactSE: Bool
  let isRegular: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  var body: some View {
    let placardShape = NotchedPlacardShape(notch: 10)
    let innerShape = NotchedPlacardShape(notch: 8)
    let ropeHeight: CGFloat = isCompactSE ? 10 : 13

    VStack(spacing: 0) {
      // Twin braided brass stage ropes dropping from the proscenium valance hem
      HStack {
        stageRope(height: ropeHeight)
          .padding(.leading, isCompactSE ? 32 : 42)
        Spacer(minLength: 0)
        stageRope(height: ropeHeight)
          .padding(.trailing, isCompactSE ? 32 : 42)
      }
      .frame(height: ropeHeight)

      Text(promptHeadline)
        .font(typeScale.promptFont)
        .foregroundStyle(DebateCurtainPalette.archivalLinen.inkPrimary)
        .multilineTextAlignment(.center)
        .lineLimit(3)
        .minimumScaleFactor(0.78)
        .frame(
          maxWidth: .infinity,
          minHeight: isRegular ? 34 : typeScale.promptSlotHeight,
          maxHeight: isRegular ? 52 : typeScale.promptSlotHeight + 6,
          alignment: .center
        )
        .padding(.horizontal, isCompactSE ? 18 : 22)
        .padding(.vertical, isCompactSE ? 8 : 10)
        .accessibilityIdentifier("debate.promptHeadline")
        .background {
          ZStack {
            placardShape
              .fill(
                LinearGradient(
                  colors: [
                    DebateCurtainPalette.archivalLinen.fabricHighlight,
                    DebateCurtainPalette.archivalLinen.fabricBase,
                  ],
                  startPoint: .top,
                  endPoint: .bottom
                )
              )
              .shadow(color: .black.opacity(0.24), radius: 10, y: 5)

            if let grain = StageArtAsset.image(for: .cottonPaperGrain) {
              Image(uiImage: grain)
                .resizable(resizingMode: .tile)
                .opacity(theme.palette.paperGrainOpacity * 0.60)
                .clipShape(placardShape)
                .allowsHitTesting(false)
            }

            // Outer burnished brass bevel frame + inner theater-colored double rule
            placardShape
              .stroke(
                LinearGradient(
                  colors: [
                    palette.trimDeep,
                    palette.trimBright,
                    palette.trimMid,
                    palette.trimBright,
                    palette.trimDeep,
                  ],
                  startPoint: .topLeading,
                  endPoint: .bottomTrailing
                ),
                lineWidth: 2.6
              )

            innerShape
              .stroke(
                (palette.isDarkFabric ? palette.fabricBase : palette.trimDeep).opacity(0.55),
                lineWidth: 1.0
              )
              .padding(4)

            // Twin top brass rope mounting grommets
            VStack {
              HStack {
                brassRivet
                  .padding(.leading, isCompactSE ? 29 : 39)
                Spacer(minLength: 0)
                brassRivet
                  .padding(.trailing, isCompactSE ? 29 : 39)
              }
              .padding(.top, 5)
              Spacer(minLength: 0)
            }
          }
        }
    }
  }

  private func stageRope(height: CGFloat) -> some View {
    Rectangle()
      .fill(
        LinearGradient(
          colors: [palette.trimDeep, palette.trimBright, palette.trimDeep],
          startPoint: .leading,
          endPoint: .trailing
        )
      )
      .frame(width: 2.6, height: height + 4)
      .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
  }

  private var brassRivet: some View {
    Circle()
      .fill(palette.trimBright)
      .frame(width: 6, height: 6)
      .overlay(Circle().stroke(palette.trimDeep, lineWidth: 1.2))
  }
}

/// Concept C: 1920s Swallowtail Broadsheet Marquee Ribbon unfurled beneath the top proscenium valance.
struct SwallowtailMarqueeBannerView: View {
  let promptHeadline: String
  let palette: DebateCurtainPalette
  let typeScale: UnifiedDebateTypeScale
  let isCompactSE: Bool
  let isRegular: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  var body: some View {
    let bannerShape = SwallowtailBannerShape(tailDepth: 15, crownLift: 5)

    VStack(spacing: 0) {
      // Short gilded clasp connecting ribbon crown to top valance center
      Capsule()
        .fill(
          LinearGradient(
            colors: [palette.trimDeep, palette.trimBright, palette.trimDeep],
            startPoint: .leading,
            endPoint: .trailing
          )
        )
        .frame(width: 34, height: 5)
        .offset(y: 2)
        .zIndex(1)

      Text(promptHeadline)
        .font(typeScale.promptFont)
        .foregroundStyle(DebateCurtainPalette.archivalLinen.inkPrimary)
        .multilineTextAlignment(.center)
        .lineLimit(3)
        .minimumScaleFactor(0.78)
        .frame(
          maxWidth: .infinity,
          minHeight: isRegular ? 34 : typeScale.promptSlotHeight,
          maxHeight: isRegular ? 52 : typeScale.promptSlotHeight + 6,
          alignment: .center
        )
        .padding(.horizontal, isCompactSE ? 26 : 30)
        .padding(.top, isCompactSE ? 10 : 12)
        .padding(.bottom, isCompactSE ? 9 : 11)
        .accessibilityIdentifier("debate.promptHeadline")
        .background {
          ZStack {
            bannerShape
              .fill(
                LinearGradient(
                  colors: [
                    DebateCurtainPalette.archivalLinen.fabricHighlight,
                    DebateCurtainPalette.archivalLinen.fabricBase,
                  ],
                  startPoint: .top,
                  endPoint: .bottom
                )
              )
              .shadow(color: .black.opacity(0.22), radius: 10, y: 4)

            if let grain = StageArtAsset.image(for: .cottonPaperGrain) {
              Image(uiImage: grain)
                .resizable(resizingMode: .tile)
                .opacity(theme.palette.paperGrainOpacity * 0.55)
                .clipShape(bannerShape)
                .allowsHitTesting(false)
            }

            // Custom theater-colored ribbon accent trim + outer metallic brass border
            bannerShape
              .stroke(
                (palette.isDarkFabric ? palette.fabricBase : palette.trimDeep).opacity(0.85),
                lineWidth: 4.5
              )
              .clipShape(bannerShape)

            bannerShape
              .stroke(
                LinearGradient(
                  colors: [
                    palette.trimDeep,
                    palette.trimBright,
                    palette.trimMid,
                    palette.trimBright,
                    palette.trimDeep,
                  ],
                  startPoint: .leading,
                  endPoint: .trailing
                ),
                lineWidth: 2.2
              )
          }
        }
    }
  }
}

/// 1920s Art Deco editorial diamond ornament divider (`─── ❖ ───`) — replaces wireframe grey strokes.
struct ArtDecoDiamondRule: View {
  let color: Color

  var body: some View {
    HStack(spacing: 8) {
      Rectangle()
        .fill(
          LinearGradient(
            colors: [color.opacity(0.05), color.opacity(0.65)],
            startPoint: .leading,
            endPoint: .trailing
          )
        )
        .frame(height: 1)

      Rectangle()
        .fill(color)
        .frame(width: 5.5, height: 5.5)
        .rotationEffect(.degrees(45))

      Rectangle()
        .fill(
          LinearGradient(
            colors: [color.opacity(0.65), color.opacity(0.05)],
            startPoint: .leading,
            endPoint: .trailing
          )
        )
        .frame(height: 1)
    }
    .accessibilityHidden(true)
  }
}

/// Inline 1920s playbill ornament banner (`─── ❖  STAMP · CROWD CUE  ❖ ───`) replacing boxy headers.
struct EditorialOrnamentHeader: View {
  let stamp: String
  let stampIdentifier: String?
  let crowdCue: String?
  let crowdCueIdentifier: String?
  let accentColor: Color
  let ruleColor: Color
  let typeScale: UnifiedDebateTypeScale

  var body: some View {
    HStack(spacing: 7) {
      taperedRule(leadingToTrailing: true)

      diamond

      HStack(spacing: 5) {
        Text(stamp)
          .font(typeScale.stampFont)
          .tracking(0.6)
          .foregroundStyle(accentColor)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
          .accessibilityIdentifier(stampIdentifier ?? "debate.ornamentStamp")

        if let crowdCue, !crowdCue.isEmpty {
          Text("·")
            .font(typeScale.stampFont)
            .foregroundStyle(ruleColor)
            .accessibilityHidden(true)

          Text(crowdCue)
            .font(typeScale.stampFont)
            .italic()
            .foregroundStyle(accentColor.opacity(0.92))
            .lineLimit(1)
            .minimumScaleFactor(0.76)
            .accessibilityIdentifier(crowdCueIdentifier ?? "debate.crowdCue")
        }
      }
      .layoutPriority(1)

      diamond

      taperedRule(leadingToTrailing: false)
    }
    .frame(height: 16)
  }

  private var diamond: some View {
    Rectangle()
      .fill(ruleColor)
      .frame(width: 4.5, height: 4.5)
      .rotationEffect(.degrees(45))
      .accessibilityHidden(true)
  }

  private func taperedRule(leadingToTrailing: Bool) -> some View {
    Rectangle()
      .fill(
        LinearGradient(
          colors: leadingToTrailing
            ? [ruleColor.opacity(0.06), ruleColor.opacity(0.70)]
            : [ruleColor.opacity(0.70), ruleColor.opacity(0.06)],
          startPoint: .leading,
          endPoint: .trailing
        )
      )
      .frame(minWidth: 10, maxWidth: .infinity, minHeight: 1, maxHeight: 1)
      .accessibilityHidden(true)
  }
}
