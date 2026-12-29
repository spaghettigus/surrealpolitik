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
        promptSlotHeight: 56,
        rebuttalSlotHeight: 52
      )
    }
    if isCompactSE {
      return UnifiedDebateTypeScale(
        promptFont: .system(.subheadline, design: .serif, weight: .bold),
        rebuttalFont: .system(.footnote, design: .serif, weight: .semibold),
        stampFont: .system(.caption2, design: .serif, weight: .bold),
        hintFont: .system(.caption2, design: .default, weight: .medium),
        dynamicTypeCap: .large,
        promptSlotHeight: 46,
        rebuttalSlotHeight: 44
      )
    }
    return UnifiedDebateTypeScale(
      promptFont: .system(.headline, design: .serif, weight: .bold),
      rebuttalFont: .system(.subheadline, design: .serif, weight: .semibold),
      stampFont: .system(.caption2, design: .serif, weight: .bold),
      hintFont: .system(.caption, design: .default, weight: .medium),
      dynamicTypeCap: .xLarge,
      promptSlotHeight: 52,
      rebuttalSlotHeight: 48
    )
  }
}

/// Scalloped 1920s theater pelmet arch curve for the top edge of a rising lower debate curtain.
nonisolated struct ScallopedCurtainTopShape: Shape {
  let archLift: CGFloat
  let scallopDepth: CGFloat
  let scallopCount: Int

  init(archLift: CGFloat = 14, scallopDepth: CGFloat = 5, scallopCount: Int = 7) {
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
      // Gentle overarching theater curve peaking in center + crisp scallop swags along the top cord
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

/// Scalloped bottom fringe for the hanging top proscenium valance banner (Concept 2).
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

/// Top scalloped metallic brass trim cord with miniature tassels at each swag crest.
struct CurtainPelmetTrimOverlay: View {
  let isDarkVelvet: Bool
  let archLift: CGFloat
  let scallopDepth: CGFloat
  let scallopCount: Int

  @Environment(\.surrealpolitikTheme) private var theme

  init(
    isDarkVelvet: Bool,
    archLift: CGFloat = 14,
    scallopDepth: CGFloat = 5,
    scallopCount: Int = 7
  ) {
    self.isDarkVelvet = isDarkVelvet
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

        // Brass stud & miniature tassel drop at each interior swag vertex
        if i > 0 {
          let pinRect = CGRect(x: x0 - 2.5, y: y0 - 2.5, width: 5, height: 5)
          ctx.fill(
            Path(ellipseIn: pinRect),
            with: .color(isDarkVelvet ? theme.palette.brassGoldBright : theme.palette.brassGoldMid)
          )
          var drop = Path()
          drop.move(to: CGPoint(x: x0, y: y0 + 2.5))
          drop.addLine(to: CGPoint(x: x0, y: y0 + 9.5))
          ctx.stroke(
            drop,
            with: .color(
              (isDarkVelvet ? theme.palette.brassGoldBright : theme.palette.brassGoldDeep)
                .opacity(0.75)
            ),
            lineWidth: 1.2
          )
          let bead = CGRect(x: x0 - 1.8, y: y0 + 8.5, width: 3.6, height: 3.6)
          ctx.fill(
            Path(ellipseIn: bead),
            with: .color(isDarkVelvet ? theme.palette.brassGoldBright : theme.palette.brassGoldMid)
          )
        }
      }

      let metallic = GraphicsContext.Shading.linearGradient(
        Gradient(colors: [
          theme.palette.brassGoldDeep,
          theme.palette.brassGoldBright,
          theme.palette.brassGoldMid,
          theme.palette.brassGoldBright,
          theme.palette.brassGoldDeep,
        ]),
        startPoint: CGPoint(x: 0, y: 0),
        endPoint: CGPoint(x: size.width, y: 0)
      )

      ctx.stroke(cord, with: metallic, style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
      ctx.stroke(
        innerFiligree,
        with: .color(
          (isDarkVelvet ? theme.palette.brassGoldBright : theme.palette.brassGoldDeep)
            .opacity(isDarkVelvet ? 0.55 : 0.45)
        ),
        lineWidth: 0.9
      )
    }
    .allowsHitTesting(false)
  }
}

/// Tactile pleated 1920s theatrical curtain background (archival linen or opera velvet) with
/// midpoint translucent mist, engraved vertical drapery folds, paper grain, and scalloped brass trim.
struct TheaterCurtainSurface: View {
  let arena: DebateArenaMetrics
  let bottomSafeInset: CGFloat
  let shadowOpacity: Double

  @Environment(\.surrealpolitikTheme) private var theme

  private var isDarkVelvet: Bool {
    arena.curtainStyle == .velvetCurtain
  }

  var body: some View {
    let archLift: CGFloat = 12
    let scallopDepth: CGFloat = 5
    let scallopCount = 7
    let shape = ScallopedCurtainTopShape(
      archLift: archLift,
      scallopDepth: scallopDepth,
      scallopCount: scallopCount
    )

    ZStack {
      // Soft midpoint frosted mist beneath the curtain cloth
      if arena.trayUsesMaterialBlur && arena.trayMaterialOpacity > 0 {
        shape
          .fill(isDarkVelvet ? .thinMaterial : .ultraThinMaterial)
          .opacity(arena.trayMaterialOpacity)
          .shadow(color: .black.opacity(shadowOpacity), radius: 16, y: -5)
      }

      // Base translucent curtain fabric (archival warm linen vs dramatic opera velvet)
      shape
        .fill(
          LinearGradient(
            colors: isDarkVelvet
              ? [
                theme.palette.velvetCurtainBase.opacity(arena.trayBackgroundOpacity),
                theme.palette.velvetCurtainDeep.opacity(
                  min(0.95, arena.trayBackgroundOpacity + 0.06)),
              ]
              : [
                theme.palette.curtainLinenBase.opacity(arena.trayBackgroundOpacity),
                theme.palette.vellumSheet.opacity(min(0.92, arena.trayBackgroundOpacity + 0.06)),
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

      // Sculptural vertical 1920s theater drapery folds + pelmet shadow + bottom woven hem
      Canvas { ctx, size in
        let pleatCount = 9
        let pleatW = size.width / CGFloat(pleatCount)
        for i in 0..<pleatCount {
          let x = CGFloat(i) * pleatW
          let rect = CGRect(x: x, y: 0, width: pleatW, height: size.height)
          let pleatShade =
            if isDarkVelvet {
              GraphicsContext.Shading.linearGradient(
                Gradient(stops: [
                  .init(color: theme.palette.velvetCurtainDeep.opacity(0.60), location: 0.0),
                  .init(color: theme.palette.velvetCurtainBase.opacity(0.08), location: 0.34),
                  .init(color: theme.palette.warmGoldOnVelvet.opacity(0.06), location: 0.50),
                  .init(color: theme.palette.velvetCurtainPleat.opacity(0.28), location: 0.76),
                  .init(color: theme.palette.velvetCurtainDeep.opacity(0.56), location: 1.0),
                ]),
                startPoint: CGPoint(x: x, y: 0),
                endPoint: CGPoint(x: x + pleatW, y: 0)
              )
            } else {
              GraphicsContext.Shading.linearGradient(
                Gradient(stops: [
                  .init(color: theme.palette.curtainLinenPleat.opacity(0.58), location: 0.0),
                  .init(color: theme.palette.vellumElevated.opacity(0.32), location: 0.36),
                  .init(color: theme.palette.curtainLinenBase.opacity(0.10), location: 0.62),
                  .init(color: theme.palette.curtainLinenPleat.opacity(0.52), location: 1.0),
                ]),
                startPoint: CGPoint(x: x, y: 0),
                endPoint: CGPoint(x: x + pleatW, y: 0)
              )
            }
          ctx.fill(Path(rect), with: pleatShade)

          // Crisp engraved drapery valley crease down each fold trough
          var crease = Path()
          crease.move(to: CGPoint(x: x, y: archLift))
          crease.addLine(to: CGPoint(x: x, y: size.height))
          ctx.stroke(
            crease,
            with: .color(
              isDarkVelvet
                ? theme.palette.velvetCurtainDeep.opacity(0.45)
                : theme.palette.brassGoldDeep.opacity(0.11)
            ),
            lineWidth: 0.9
          )
        }

        // Soft upper text-readability linen veil so prompt & rebuttal stay razor-crisp over the stage
        let readingVeilH = min(size.height * 0.42, 170)
        ctx.fill(
          Path(CGRect(x: 0, y: 0, width: size.width, height: readingVeilH)),
          with: .linearGradient(
            Gradient(colors: [
              (isDarkVelvet ? theme.palette.velvetCurtainBase : theme.palette.curtainLinenBase)
                .opacity(isDarkVelvet ? 0.24 : 0.28),
              .clear,
            ]),
            startPoint: CGPoint(x: 0, y: 0),
            endPoint: CGPoint(x: 0, y: readingVeilH)
          )
        )

        // Pelmet overhang cast shadow beneath the scalloped top cord for architectural depth
        let overhangRect = CGRect(x: 0, y: 0, width: size.width, height: 30)
        ctx.fill(
          Path(overhangRect),
          with: .linearGradient(
            Gradient(colors: [
              .black.opacity(isDarkVelvet ? 0.34 : 0.13),
              .clear,
            ]),
            startPoint: CGPoint(x: 0, y: 0),
            endPoint: CGPoint(x: 0, y: 30)
          )
        )

        // Subtle weighted theater hem band near the foot of the curtain
        let hemY = max(44, size.height - bottomSafeInset - 12)
        var hemRule = Path()
        hemRule.move(to: CGPoint(x: 0, y: hemY))
        hemRule.addLine(to: CGPoint(x: size.width, y: hemY))
        ctx.stroke(
          hemRule,
          with: .color(
            (isDarkVelvet ? theme.palette.brassGoldMid : theme.palette.brassGoldDeep)
              .opacity(isDarkVelvet ? 0.35 : 0.22)
          ),
          lineWidth: 1.0
        )
      }
      .clipShape(shape)
      .allowsHitTesting(false)

      // Fine Cotton Broadsheet archival paper grain texture
      if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
        Image(uiImage: grain)
          .resizable(resizingMode: .tile)
          .opacity(isDarkVelvet ? 0.08 : theme.palette.paperGrainOpacity * 0.65)
          .clipShape(shape)
          .allowsHitTesting(false)
      }

      // Gilded scalloped brass pelmet cord + tassels along top rim
      CurtainPelmetTrimOverlay(
        isDarkVelvet: isDarkVelvet,
        archLift: archLift,
        scallopDepth: scallopDepth,
        scallopCount: scallopCount
      )
    }
    .padding(.bottom, -(bottomSafeInset + 4))
    .ignoresSafeArea(edges: .bottom)
  }
}

/// Hanging scalloped theater marquee valance suspended below the HUD (Concept 2 `dualCurtain`).
/// Drops into place during picks and rises back up into the proscenium arch on Reveal.
struct TopQuestionValanceBanner: View {
  let promptHeadline: String
  let typeScale: UnifiedDebateTypeScale
  let isCompactSE: Bool
  let isRegular: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  var body: some View {
    let shape = ScallopedValanceBottomShape(scallopDepth: 6, scallopCount: 7)

    VStack(spacing: 0) {
      Text(promptHeadline)
        .font(typeScale.promptFont)
        .foregroundStyle(theme.palette.inkPrimary)
        .multilineTextAlignment(.center)
        .lineLimit(3)
        .minimumScaleFactor(0.80)
        .frame(
          maxWidth: .infinity,
          minHeight: isRegular ? 36 : typeScale.promptSlotHeight,
          alignment: .center
        )
        .padding(.horizontal, isCompactSE ? 16 : 22)
        .padding(.top, isCompactSE ? 9 : 10)
        .padding(.bottom, isCompactSE ? 13 : 15)
        .accessibilityIdentifier("debate.promptHeadline")
    }
    .background {
      ZStack {
        shape
          .fill(.ultraThinMaterial)
          .opacity(0.30)
          .shadow(color: .black.opacity(0.12), radius: 10, y: 4)

        shape
          .fill(
            LinearGradient(
              colors: [
                theme.palette.vellumElevated.opacity(0.92),
                theme.palette.curtainLinenBase.opacity(0.86),
              ],
              startPoint: .top,
              endPoint: .bottom
            )
          )

        // Subtle linen pleats + hanging valance tassel pins
        Canvas { ctx, size in
          let pleatCount = 12
          let pleatW = size.width / CGFloat(pleatCount)
          for i in 0..<pleatCount {
            let x = CGFloat(i) * pleatW
            let rect = CGRect(x: x, y: 0, width: pleatW, height: size.height)
            ctx.fill(
              Path(rect),
              with: .linearGradient(
                Gradient(colors: [
                  theme.palette.curtainLinenPleat.opacity(0.24),
                  theme.palette.vellumElevated.opacity(0.14),
                  theme.palette.curtainLinenPleat.opacity(0.20),
                ]),
                startPoint: CGPoint(x: x, y: 0),
                endPoint: CGPoint(x: x + pleatW, y: 0)
              )
            )
          }

          // Top gilded brass suspension bar
          let barRect = CGRect(x: 0, y: 0, width: size.width, height: 3.0)
          ctx.fill(
            Path(barRect),
            with: .linearGradient(
              Gradient(colors: [
                theme.palette.brassGoldDeep,
                theme.palette.brassGoldBright,
                theme.palette.brassGoldMid,
                theme.palette.brassGoldBright,
                theme.palette.brassGoldDeep,
              ]),
              startPoint: CGPoint(x: 0, y: 0),
              endPoint: CGPoint(x: size.width, y: 0)
            )
          )

          // Brass beads at bottom scallop crests
          let scallopCount = 7
          let step = size.width / CGFloat(scallopCount)
          let baseY = size.height - 6
          for i in 1..<scallopCount {
            let x = CGFloat(i) * step
            let pin = CGRect(x: x - 2.2, y: baseY - 2.2, width: 4.4, height: 4.4)
            ctx.fill(Path(ellipseIn: pin), with: .color(theme.palette.brassGoldMid))
          }
        }
        .clipShape(shape)

        if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
          Image(uiImage: grain)
            .resizable(resizingMode: .tile)
            .opacity(theme.palette.paperGrainOpacity * 0.55)
            .clipShape(shape)
            .allowsHitTesting(false)
        }

        shape
          .stroke(
            LinearGradient(
              colors: [
                theme.palette.brassGoldDeep,
                theme.palette.brassGoldBright,
                theme.palette.brassGoldMid,
                theme.palette.brassGoldBright,
                theme.palette.brassGoldDeep,
              ],
              startPoint: .leading,
              endPoint: .trailing
            ),
            lineWidth: 2.0
          )
      }
    }
    .dynamicTypeSize(...typeScale.dynamicTypeCap)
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
