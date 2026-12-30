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

/// Sculptural 3D vertical drapery folds shared by both top and bottom theater curtains.
struct PleatedDraperyCanvas: View {
  let palette: DebateCurtainPalette
  let pleatCount: Int
  let topShadowHeight: CGFloat
  let bottomHemOffset: CGFloat?

  var body: some View {
    Canvas { ctx, size in
      let pleatW = size.width / CGFloat(max(4, pleatCount))
      for i in 0..<max(4, pleatCount) {
        let x = CGFloat(i) * pleatW
        let rect = CGRect(x: x, y: 0, width: pleatW, height: size.height)
        let shade =
          if palette.isDarkFabric {
            GraphicsContext.Shading.linearGradient(
              Gradient(stops: [
                .init(color: palette.fabricDeep.opacity(0.62), location: 0.0),
                .init(color: palette.fabricBase.opacity(0.08), location: 0.34),
                .init(color: palette.fabricHighlight.opacity(0.18), location: 0.50),
                .init(color: palette.fabricPleat.opacity(0.30), location: 0.76),
                .init(color: palette.fabricDeep.opacity(0.56), location: 1.0),
              ]),
              startPoint: CGPoint(x: x, y: 0),
              endPoint: CGPoint(x: x + pleatW, y: 0)
            )
          } else {
            GraphicsContext.Shading.linearGradient(
              Gradient(stops: [
                .init(color: palette.fabricPleat.opacity(0.56), location: 0.0),
                .init(color: palette.fabricHighlight.opacity(0.34), location: 0.38),
                .init(color: palette.fabricBase.opacity(0.10), location: 0.64),
                .init(color: palette.fabricPleat.opacity(0.50), location: 1.0),
              ]),
              startPoint: CGPoint(x: x, y: 0),
              endPoint: CGPoint(x: x + pleatW, y: 0)
            )
          }
        ctx.fill(Path(rect), with: shade)

        var crease = Path()
        crease.move(to: CGPoint(x: x, y: 0))
        crease.addLine(to: CGPoint(x: x, y: size.height))
        ctx.stroke(
          crease,
          with: .color(
            palette.isDarkFabric
              ? palette.fabricDeep.opacity(0.45)
              : palette.trimDeep.opacity(0.11)
          ),
          lineWidth: 0.9
        )
      }

      if topShadowHeight > 0 {
        ctx.fill(
          Path(CGRect(x: 0, y: 0, width: size.width, height: topShadowHeight)),
          with: .linearGradient(
            Gradient(colors: [
              .black.opacity(palette.isDarkFabric ? 0.32 : 0.12),
              .clear,
            ]),
            startPoint: CGPoint(x: 0, y: 0),
            endPoint: CGPoint(x: 0, y: topShadowHeight)
          )
        )
      }

      if let bottomHemOffset {
        let hemY = max(32, size.height - bottomHemOffset)
        var hemRule = Path()
        hemRule.move(to: CGPoint(x: 0, y: hemY))
        hemRule.addLine(to: CGPoint(x: size.width, y: hemY))
        ctx.stroke(
          hemRule,
          with: .color(
            (palette.isDarkFabric ? palette.trimMid : palette.trimDeep)
              .opacity(palette.isDarkFabric ? 0.36 : 0.22)
          ),
          lineWidth: 1.0
        )
      }
    }
    .allowsHitTesting(false)
  }
}

/// Tactile pleated 1920s theatrical lower curtain background with customizable fabric color,
/// midpoint translucency, sculptural drapery folds, paper grain, and scalloped brass pelmet.
struct TheaterCurtainSurface: View {
  let arena: DebateArenaMetrics
  let bottomSafeInset: CGFloat
  let shadowOpacity: Double

  @Environment(\.surrealpolitikTheme) private var theme

  var body: some View {
    let palette = arena.curtainPalette
    let archLift: CGFloat = 12
    let scallopDepth: CGFloat = 5
    let scallopCount = 7
    let shape = ScallopedCurtainTopShape(
      archLift: archLift,
      scallopDepth: scallopDepth,
      scallopCount: scallopCount
    )

    ZStack {
      if arena.trayUsesMaterialBlur && arena.trayMaterialOpacity > 0 {
        shape
          .fill(palette.isDarkFabric ? .thinMaterial : .ultraThinMaterial)
          .opacity(arena.trayMaterialOpacity)
          .shadow(color: .black.opacity(shadowOpacity), radius: 16, y: -5)
      }

      shape
        .fill(
          LinearGradient(
            colors: [
              palette.fabricBase.opacity(arena.trayBackgroundOpacity),
              palette.fabricDeep.opacity(min(0.94, arena.trayBackgroundOpacity + 0.06)),
            ],
            startPoint: .top,
            endPoint: .bottom
          )
        )
        .shadow(
          color: .black.opacity(
            arena.trayUsesMaterialBlur && arena.trayMaterialOpacity > 0 ? 0 : shadowOpacity
          ),
          radius: 16,
          y: -5
        )

      PleatedDraperyCanvas(
        palette: palette,
        pleatCount: 9,
        topShadowHeight: 28,
        bottomHemOffset: bottomSafeInset + 12
      )
      .clipShape(shape)

      // Subtle upper text-readability linen/velvet veil behind the rebuttal quote
      LinearGradient(
        colors: [
          palette.fabricBase.opacity(palette.isDarkFabric ? 0.22 : 0.26),
          .clear,
        ],
        startPoint: .top,
        endPoint: .center
      )
      .clipShape(shape)
      .allowsHitTesting(false)

      if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
        Image(uiImage: grain)
          .resizable(resizingMode: .tile)
          .opacity(palette.isDarkFabric ? 0.09 : theme.palette.paperGrainOpacity * 0.65)
          .clipShape(shape)
          .allowsHitTesting(false)
      }

      CurtainPelmetTrimOverlay(
        palette: palette,
        archLift: archLift,
        scallopDepth: scallopDepth,
        scallopCount: scallopCount
      )
    }
    .padding(.bottom, -(bottomSafeInset + 4))
    .ignoresSafeArea(edges: .bottom)
  }
}

/// Unified Top Proscenium Curtain Assembly:
/// - Base level always holds the HUD widgets (`Quit`, `Topic 1/3`, `YOU / OPP` score & swing bar)
///   beneath a gilded brass rod so the iOS status bar stays crisp on light archival paper.
/// - During an active Turn, smoothly unfurls according to `arena.topPresentation`:
///   1. `.expandingCurtain`: the pleated top curtain itself expands downward to carry the prompt.
///   2. `.hangingSign`: two braided brass stage ropes lower a 1920s notched vaudeville placard.
///   3. `.marqueeBanner`: a swallowtail broadsheet marquee ribbon unfurls below the top valance.
/// - On Reveal, the prompt retracts cleanly back up while the HUD widgets remain rock-steady.
struct TopProsceniumCurtainView<HUDContent: View>: View {
  let arena: DebateArenaMetrics
  let promptHeadline: String
  let isExpanded: Bool
  let contentMaxW: CGFloat
  let topSafeInset: CGFloat
  let isCompactSE: Bool
  let isRegular: Bool
  let typeScale: UnifiedDebateTypeScale
  @ViewBuilder let hudContent: () -> HUDContent

  @Environment(\.surrealpolitikTheme) private var theme

  var body: some View {
    let palette = arena.curtainPalette
    let scallopDepth: CGFloat = 6
    let scallopCount = isRegular ? 11 : 7
    let shape = ScallopedValanceBottomShape(
      scallopDepth: scallopDepth,
      scallopCount: scallopCount
    )

    VStack(spacing: 0) {
      // Top archival status-bar cornice + burnished brass curtain rod (keeps black status bar readable!)
      ZStack(alignment: .bottom) {
        Rectangle()
          .fill(theme.palette.vellumSheet.opacity(0.96))
          .frame(height: max(0, topSafeInset) + 4)
          .padding(.top, -max(0, topSafeInset))
          .ignoresSafeArea(edges: .top)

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
          .frame(height: 2.5)
      }

      // Base + (in .expandingCurtain) Expanded Pleated Top Proscenium Curtain
      VStack(spacing: 0) {
        hudContent()
          .frame(maxWidth: contentMaxW)
          .padding(.horizontal, isCompactSE ? 12 : 16)
          .padding(.top, isCompactSE ? 5 : 7)
          .padding(.bottom, isExpanded && arena.topPresentation == .expandingCurtain ? 6 : 11)

        if isExpanded && arena.topPresentation == .expandingCurtain {
          VStack(spacing: isCompactSE ? 4 : 6) {
            ArtDecoDiamondRule(
              color: (palette.isDarkFabric ? palette.trimBright : palette.trimMid).opacity(0.75)
            )
            .frame(maxWidth: min(contentMaxW, 340))
            .padding(.horizontal, 28)

            Text(promptHeadline)
              .font(typeScale.promptFont)
              .foregroundStyle(palette.inkPrimary)
              .multilineTextAlignment(.center)
              .lineLimit(3)
              .minimumScaleFactor(0.78)
              .frame(
                maxWidth: contentMaxW,
                minHeight: isRegular ? 34 : typeScale.promptSlotHeight,
                maxHeight: isRegular ? 52 : typeScale.promptSlotHeight + 6,
                alignment: .center
              )
              .padding(.horizontal, isCompactSE ? 16 : 24)
              .padding(.bottom, isCompactSE ? 12 : 14)
              .accessibilityIdentifier("debate.promptHeadline")
          }
          .transition(.move(edge: .top).combined(with: .opacity))
        }
      }
      .frame(maxWidth: .infinity)
      .background {
        ZStack {
          if arena.trayUsesMaterialBlur && arena.trayMaterialOpacity > 0 {
            shape
              .fill(palette.isDarkFabric ? .thinMaterial : .ultraThinMaterial)
              .opacity(arena.trayMaterialOpacity)
              .shadow(color: .black.opacity(palette.isDarkFabric ? 0.24 : 0.12), radius: 10, y: 4)
          }

          shape
            .fill(
              LinearGradient(
                colors: [
                  palette.fabricDeep.opacity(min(0.95, arena.trayBackgroundOpacity + 0.08)),
                  palette.fabricBase.opacity(min(0.92, arena.trayBackgroundOpacity + 0.04)),
                ],
                startPoint: .top,
                endPoint: .bottom
              )
            )

          PleatedDraperyCanvas(
            palette: palette,
            pleatCount: isRegular ? 13 : 9,
            topShadowHeight: 16,
            bottomHemOffset: nil
          )
          .clipShape(shape)

          if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
            Image(uiImage: grain)
              .resizable(resizingMode: .tile)
              .opacity(palette.isDarkFabric ? 0.08 : theme.palette.paperGrainOpacity * 0.55)
              .clipShape(shape)
              .allowsHitTesting(false)
          }

          TopValanceFringeOverlay(
            palette: palette,
            scallopDepth: scallopDepth,
            scallopCount: scallopCount
          )
        }
      }

      // Suspended Sign or Swallowtail Marquee Ribbon hanging cleanly from the base curtain's hem
      if isExpanded && arena.topPresentation == .hangingSign {
        HangingVaudevilleSignView(
          promptHeadline: promptHeadline,
          palette: palette,
          typeScale: typeScale,
          isCompactSE: isCompactSE,
          isRegular: isRegular
        )
        .frame(maxWidth: min(contentMaxW, isRegular ? 520 : 352))
        .padding(.horizontal, isCompactSE ? 18 : 22)
        .padding(.top, -3)
        .transition(.move(edge: .top).combined(with: .opacity))
      } else if isExpanded && arena.topPresentation == .marqueeBanner {
        SwallowtailMarqueeBannerView(
          promptHeadline: promptHeadline,
          palette: palette,
          typeScale: typeScale,
          isCompactSE: isCompactSE,
          isRegular: isRegular
        )
        .frame(maxWidth: min(contentMaxW, isRegular ? 560 : 370))
        .padding(.horizontal, isCompactSE ? 10 : 12)
        .padding(.top, -2)
        .transition(.move(edge: .top).combined(with: .opacity))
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
        .foregroundStyle(theme.palette.inkPrimary)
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
                    theme.palette.vellumElevated,
                    theme.palette.curtainLinenBase,
                  ],
                  startPoint: .top,
                  endPoint: .bottom
                )
              )
              .shadow(color: .black.opacity(0.20), radius: 10, y: 5)

            if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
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
        .foregroundStyle(theme.palette.inkPrimary)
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
                    theme.palette.vellumElevated,
                    theme.palette.curtainLinenBase,
                  ],
                  startPoint: .top,
                  endPoint: .bottom
                )
              )
              .shadow(color: .black.opacity(0.18), radius: 10, y: 4)

            if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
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
