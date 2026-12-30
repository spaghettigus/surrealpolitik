import GameCore
import SwiftUI
import UIKit

/// Legacy alias delegating to the unified `StageArtAsset` cache (no duplicate image storage).
public enum BroadsheetArtAsset: String, CaseIterable, Sendable {
  case archTop = "broadsheet_arch_top"
  case curtainLeft = "broadsheet_curtain_left"
  case curtainRight = "broadsheet_curtain_right"
  case floorBoards = "broadsheet_floor_boards"
  case cottonPaperGrain = "cotton_paper_grain"

  private var stageAsset: StageArtAsset {
    switch self {
    case .archTop: .broadsheetArch
    case .curtainLeft: .broadsheetCurtainLeft
    case .curtainRight: .broadsheetCurtainRight
    case .floorBoards: .broadsheetFloor
    case .cottonPaperGrain: .cottonPaperGrain
    }
  }

  public static func url(for asset: BroadsheetArtAsset) -> URL? {
    StageArtAsset.url(for: asset.stageAsset)
  }

  public static func image(for asset: BroadsheetArtAsset) -> UIImage? {
    StageArtAsset.image(for: asset.stageAsset)
  }
}

/// Modular stage and podium WebP asset registry with hard production size ceilings.
public enum StageArtAsset: String, CaseIterable, Sendable {
  // Standard Broadsheet theme parts (<= 1.2 MB combined)
  case broadsheetArch = "broadsheet_arch_top"
  case broadsheetCurtainLeft = "broadsheet_curtain_left"
  case broadsheetCurtainRight = "broadsheet_curtain_right"
  case broadsheetFloor = "broadsheet_floor_boards"
  case cottonPaperGrain = "cotton_paper_grain"

  // Midnight Grand Opera theme parts (<= 1.2 MB combined)
  case operaArch = "opera_arch_top"
  case operaCurtainLeft = "opera_curtain_left"
  case operaCurtainRight = "opera_curtain_right"
  case operaFloor = "opera_floor_boards"

  // Modular personal podiums (<= 80 KB each)
  case podiumBroadsheet = "podium_broadsheet_lectern"
  case podiumOpera = "podium_grand_opera"

  /// Production byte ceiling per complete modular stage theme (1.2 MB).
  public static let maxThemeBytes = 1_200_000
  /// Production byte ceiling per individual podium asset (80 KB).
  public static let maxPodiumBytes = 80_000

  public static let broadsheetThemeAssets: [StageArtAsset] = [
    .broadsheetArch, .broadsheetCurtainLeft, .broadsheetCurtainRight, .broadsheetFloor,
    .cottonPaperGrain,
  ]

  public static let operaThemeAssets: [StageArtAsset] = [
    .operaArch, .operaCurtainLeft, .operaCurtainRight, .operaFloor,
  ]

  public static let podiumAssets: [StageArtAsset] = [
    .podiumBroadsheet, .podiumOpera,
  ]

  private static let cache: NSCache<NSString, UIImage> = {
    let store = NSCache<NSString, UIImage>()
    store.countLimit = 14
    store.totalCostLimit = 24 * 1024 * 1024
    return store
  }()
  private static var decodedKeys: Set<String> = []

  public static func url(for asset: StageArtAsset) -> URL? {
    Bundle.module.url(forResource: asset.rawValue, withExtension: "webp")
      ?? Bundle.module.url(forResource: asset.rawValue, withExtension: "png")
  }

  public static func image(for asset: StageArtAsset) -> UIImage? {
    let key = asset.rawValue as NSString
    if let cached = cache.object(forKey: key) {
      return cached
    }
    decodedKeys.remove(asset.rawValue)
    guard let fileURL = url(for: asset), let loaded = UIImage(contentsOfFile: fileURL.path) else {
      return nil
    }
    let cost = Int(loaded.size.width * loaded.size.height * loaded.scale * loaded.scale * 4)
    cache.setObject(loaded, forKey: key, cost: max(1, cost))
    return loaded
  }

  /// Decodes and prewarms the active stage's bitmaps off the main thread so switching
  /// theaters never drops frames on compact iPhones. Replaces any lazily-loaded undecoded image.
  public static func prewarm(stageLook: StageLook) async {
    let themeId = stageLook.resolvedThemeForRendering.id
    let assets: [StageArtAsset] = [
      arch(for: themeId),
      curtainLeft(for: themeId),
      curtainRight(for: themeId),
      floor(for: themeId),
      podium(for: stageLook.resolvedPodiumForRendering.id),
    ]
    for asset in assets {
      let key = asset.rawValue as NSString
      if decodedKeys.contains(asset.rawValue), cache.object(forKey: key) != nil { continue }
      guard let fileURL = url(for: asset) else { continue }
      let prepared: UIImage? = await Task.detached(priority: .utility) {
        guard let raw = UIImage(contentsOfFile: fileURL.path) else { return nil }
        return await raw.byPreparingForDisplay() ?? raw
      }.value
      if let prepared {
        let cost = Int(
          prepared.size.width * prepared.size.height * prepared.scale * prepared.scale * 4)
        cache.setObject(prepared, forKey: key, cost: max(1, cost))
        decodedKeys.insert(asset.rawValue)
      }
    }
  }

  public static func arch(for themeId: String) -> StageArtAsset {
    themeId == StageCatalog.midnightGrandOperaId ? .operaArch : .broadsheetArch
  }

  public static func curtainLeft(for themeId: String) -> StageArtAsset {
    themeId == StageCatalog.midnightGrandOperaId ? .operaCurtainLeft : .broadsheetCurtainLeft
  }

  public static func curtainRight(for themeId: String) -> StageArtAsset {
    themeId == StageCatalog.midnightGrandOperaId ? .operaCurtainRight : .broadsheetCurtainRight
  }

  public static func floor(for themeId: String) -> StageArtAsset {
    themeId == StageCatalog.midnightGrandOperaId ? .operaFloor : .broadsheetFloor
  }

  public static func podium(for podiumId: String) -> StageArtAsset {
    podiumId == StageCatalog.grandOperaPodiumId ? .podiumOpera : .podiumBroadsheet
  }
}

/// Native SwiftUI stage lighting & atmospheric effects rendered on a 30 Hz Canvas.
/// Runs when Gilded Footlights are equipped and halts automatically under
/// `accessibilityReduceMotion`, backgrounded `scenePhase`, or covered overlays.
public struct StageEffectsView: View {
  public let lightingId: String
  public let spotlightSide: TheaterStageBackdrop.SpotlightSide
  public let isDarkBackdrop: Bool
  public let isActive: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase

  public init(
    lightingId: String,
    spotlightSide: TheaterStageBackdrop.SpotlightSide,
    isDarkBackdrop: Bool,
    isActive: Bool = true
  ) {
    self.lightingId = lightingId
    self.spotlightSide = spotlightSide
    self.isDarkBackdrop = isDarkBackdrop
    self.isActive = isActive
  }

  private var isFootlights: Bool {
    lightingId == StageCatalog.gildedFootlightsId
  }

  public var body: some View {
    Group {
      if isFootlights && !reduceMotion && isActive && scenePhase == .active {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
          Canvas { ctx, size in
            let t = context.date.timeIntervalSinceReferenceDate
            drawLighting(in: &ctx, size: size, phase: t)
          }
        }
      } else {
        Canvas { ctx, size in
          drawLighting(in: &ctx, size: size, phase: 0)
        }
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private func drawLighting(in ctx: inout GraphicsContext, size: CGSize, phase: Double) {
    if isFootlights {
      // 1. Twin crossing Art Deco opera spotlight beams spanning the visible upper stage
      let sway = sin(phase * 0.55) * 14.0
      drawCone(
        &ctx,
        topX: size.width * 0.18,
        bottomX: size.width * 0.34 + sway,
        size: size,
        opacity: isDarkBackdrop ? 0.24 : 0.18,
        color: theme.palette.footlightBeamGold
      )
      drawCone(
        &ctx,
        topX: size.width * 0.82,
        bottomX: size.width * 0.66 - sway,
        size: size,
        opacity: isDarkBackdrop ? 0.24 : 0.18,
        color: theme.palette.footlightBeamGold
      )

      // 2. Slow drifting golden dust motes concentrated inside the visible upper stage area
      // (static at phase=0 when Reduce Motion is enabled)
      let moteColor = theme.palette.footlightMoteGold
      for idx in 0..<14 {
        let seed = Double(idx) * 1.6180339
        let baseX = (seed.truncatingRemainder(dividingBy: 1.0)) * 0.72 + 0.14
        let driftX = sin(phase * (0.28 + Double(idx % 4) * 0.07) + seed * 6.0) * 12.0
        let baseY = ((seed * 2.31).truncatingRemainder(dividingBy: 1.0)) * 0.46 + 0.08
        let riseY = (phase * (0.010 + Double(idx % 3) * 0.004) + baseY).truncatingRemainder(
          dividingBy: 0.48
        )
        let x = size.width * baseX + driftX
        let y = size.height * (0.58 - riseY)
        let radius = CGFloat(idx.isMultiple(of: 3) ? 2.4 : 1.5)
        let twinkle = 0.38 + 0.44 * (0.5 + 0.5 * sin(phase * 1.3 + seed * 10.0))
        let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
        ctx.fill(Path(ellipseIn: rect), with: .color(moteColor.opacity(twinkle)))
      }
    } else if isDarkBackdrop {
      // Static moonlit opera house ambient wash when Parlor Daylight is chosen on Grand Opera
      let ambientRect = CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.62)
      ctx.fill(
        Path(ambientRect),
        with: .radialGradient(
          Gradient(colors: [
            theme.palette.operaDaylightAmbient.opacity(0.16),
            theme.palette.operaDaylightAmbient.opacity(0.05),
            Color.clear,
          ]),
          center: CGPoint(x: size.width * 0.5, y: size.height * 0.22),
          startRadius: 12,
          endRadius: max(size.width * 0.56, 220)
        )
      )
    }

    // 3. Semantic reveal / solo spotlight cone
    switch spotlightSide {
    case .balanced:
      return
    case .leftWinner:
      drawCone(
        &ctx,
        topX: size.width * 0.28,
        bottomX: size.width * 0.28,
        size: size,
        opacity: isDarkBackdrop ? 0.34 : 0.72,
        color: isDarkBackdrop ? theme.palette.darkStageYouSpotlight : theme.palette.youGoldSurface
      )
    case .rightWinner:
      drawCone(
        &ctx,
        topX: size.width * 0.72,
        bottomX: size.width * 0.72,
        size: size,
        opacity: isDarkBackdrop ? 0.34 : 0.72,
        color: isDarkBackdrop ? theme.palette.darkStageOppSpotlight : theme.palette.oppCobaltSurface
      )
    case .centerSolo:
      drawCone(
        &ctx,
        topX: size.width * 0.50,
        bottomX: size.width * 0.50,
        size: size,
        opacity: isDarkBackdrop ? 0.22 : 0.45,
        color: isDarkBackdrop ? theme.palette.darkStageSoloSpotlight : theme.palette.spotlightWarm
      )
    }
  }

  private func drawCone(
    _ ctx: inout GraphicsContext,
    topX: CGFloat,
    bottomX: CGFloat,
    size: CGSize,
    opacity: Double,
    color: Color
  ) {
    var path = Path()
    path.move(to: CGPoint(x: topX - 24, y: 56))
    path.addLine(to: CGPoint(x: topX + 24, y: 56))
    path.addLine(to: CGPoint(x: bottomX + size.width * 0.28, y: size.height * 0.66))
    path.addLine(to: CGPoint(x: bottomX - size.width * 0.28, y: size.height * 0.66))
    path.closeSubpath()
    ctx.fill(
      path,
      with: .linearGradient(
        Gradient(colors: [color.opacity(opacity), color.opacity(0.0)]),
        startPoint: CGPoint(x: topX, y: 56),
        endPoint: CGPoint(x: bottomX, y: size.height * 0.66)
      )
    )
  }
}

/// Hand-inked personal debate lectern/podium anchored beside a candidate on the stage floorboards.
public struct StagePodiumView: View {
  public let podiumId: String
  public let height: CGFloat

  public init(
    podiumId: String,
    height: CGFloat = 92
  ) {
    self.podiumId = podiumId
    self.height = height
  }

  public var body: some View {
    let asset = StageArtAsset.podium(for: podiumId)

    Group {
      if let img = StageArtAsset.image(for: asset) {
        Image(uiImage: img)
          .resizable()
          .aspectRatio(contentMode: .fit)
          .frame(height: height)
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// Unified modular 1920s Theater stage shell supporting Standard Broadsheet and Midnight Grand Opera.
/// Splits cleanly into Backdrop/Arch, Curtains, Floor, Podiums, and native SwiftUI Lighting.
public struct TheaterStageBackdrop: View {
  public let route: SurrealpolitikRoute
  public let showBoardFloor: Bool
  public let floorHeight: CGFloat?
  public let dimmed: Bool
  public let spotlightSide: SpotlightSide
  /// When `false`, the backdrop starts directly beneath an integrated `PlaybillMarqueeHeader`
  /// so the proscenium arch, hanging crescent moon, and curtains sit 100% unobstructed below it.
  public let ignoresTopSafeArea: Bool
  /// Active modular stage look (theme + lighting). Defaults to Standard Broadsheet.
  public let stageLook: StageLook
  public let isActive: Bool

  public nonisolated enum SpotlightSide: Equatable, Sendable {
    case balanced
    case leftWinner
    case rightWinner
    case centerSolo
  }

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass

  public init(
    route: SurrealpolitikRoute,
    showBoardFloor: Bool = true,
    floorHeight: CGFloat? = nil,
    dimmed: Bool = false,
    spotlightSide: SpotlightSide = .balanced,
    ignoresTopSafeArea: Bool = true,
    stageLook: StageLook = .standardBroadsheet,
    isActive: Bool = true
  ) {
    self.route = route
    self.showBoardFloor = showBoardFloor
    self.floorHeight = floorHeight
    self.dimmed = dimmed
    self.spotlightSide = spotlightSide
    self.ignoresTopSafeArea = ignoresTopSafeArea
    self.stageLook = stageLook
    self.isActive = isActive
  }

  private var resolvedTheme: StageThemeItem {
    stageLook.resolvedThemeForRendering
  }

  public var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let isRegular = horizontalSizeClass == .regular
      let archAspect: CGFloat = 570.0 / 1436.0
      let archHeight: CGFloat = isRegular ? min(w * archAspect, h * 0.28) : w * archAspect
      let curtainW: CGFloat = isRegular ? min(w * 0.225, 196) : w * 0.225
      let curtainHeight: CGFloat = max(h * 0.72, h - archHeight * 0.42)
      let curtainFallbackW = theme.curtainWidth(for: route, containerWidth: w)
      let isDark = resolvedTheme.isDarkBackdrop

      ZStack(alignment: .top) {
        // 1. Modular backdrop base gradient (Fine Cotton archival paper vs. Midnight Grand Opera indigo)
        if isDark {
          LinearGradient(
            colors: [
              theme.palette.operaNightTop,
              theme.palette.operaNightMid,
              theme.palette.operaNightBottom,
            ],
            startPoint: .top,
            endPoint: .bottom
          )
        } else {
          LinearGradient(
            colors: [
              theme.palette.stageSunlitTop,
              theme.palette.stageSunlitMid,
              theme.palette.stageSunlitBottom,
            ],
            startPoint: .top,
            endPoint: .bottom
          )
        }

        // 2. Seamless archival cotton paper grain tile edge-to-edge under safe area
        if !isDark, let grain = StageArtAsset.image(for: .cottonPaperGrain) {
          Image(uiImage: grain)
            .resizable(resizingMode: .tile)
            .opacity(theme.palette.paperGrainOpacity)
            .allowsHitTesting(false)
        }

        // 3. Native SwiftUI lighting & atmospheric effects (spotlights, footlights, golden dust motes)
        StageEffectsView(
          lightingId: stageLook.resolvedLightingForRendering.id,
          spotlightSide: spotlightSide,
          isDarkBackdrop: isDark,
          isActive: isActive
        )

        // 4. Engraved perspective floorboards at the stage base (when enabled on backdrop)
        if showBoardFloor {
          VStack(spacing: 0) {
            Spacer(minLength: 0)
            StageFloorBand(
              height: floorHeight ?? max(180, h * 0.24),
              stageThemeId: resolvedTheme.id,
              isFootlightsEnabled: stageLook.resolvedLightingForRendering.id
                == StageCatalog.gildedFootlightsId
            )
          }
        }

        // 5. Full-bleed modular curtains flanking left & right edges
        HStack(alignment: .top, spacing: 0) {
          modularCurtain(
            asset: StageArtAsset.curtainLeft(for: resolvedTheme.id),
            isLeft: true,
            width: curtainW,
            height: curtainHeight,
            fallbackWidth: curtainFallbackW
          )
          Spacer(minLength: 0)
          modularCurtain(
            asset: StageArtAsset.curtainRight(for: resolvedTheme.id),
            isLeft: false,
            width: curtainW,
            height: curtainHeight,
            fallbackWidth: curtainFallbackW
          )
        }
        .padding(.top, archHeight * 0.62)
        .allowsHitTesting(false)

        // 6. Full-bleed hand-etched Art Deco proscenium arch with hanging crescent moon & stars
        if let arch = StageArtAsset.image(for: StageArtAsset.arch(for: resolvedTheme.id)) {
          Image(uiImage: arch)
            .resizable()
            .frame(width: w, height: archHeight, alignment: .top)
            .mask {
              LinearGradient(
                stops: [
                  .init(
                    color: .black.opacity(ignoresTopSafeArea ? (isRegular ? 0.35 : 0.72) : 1.0),
                    location: 0.0),
                  .init(color: .black, location: isRegular ? 0.16 : 0.10),
                  .init(color: .black, location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
              )
            }
            .allowsHitTesting(false)
        } else {
          Rectangle()
            .fill(theme.palette.curtainRed)
            .frame(width: w, height: archHeight * 0.5)
            .overlay(alignment: .bottom) {
              Rectangle()
                .fill(theme.palette.hairline)
                .frame(height: theme.metrics.hairlineWidth)
            }
        }

        if dimmed {
          Color.black.opacity(0.24)
        }
      }
      .frame(width: w, height: h)
    }
    .ignoresSafeArea(edges: ignoresTopSafeArea ? .all : [.bottom, .horizontal])
    .accessibilityHidden(true)
  }

  @ViewBuilder
  private func modularCurtain(
    asset: StageArtAsset,
    isLeft: Bool,
    width: CGFloat,
    height: CGFloat,
    fallbackWidth: CGFloat
  ) -> some View {
    if let img = StageArtAsset.image(for: asset) {
      Image(uiImage: img)
        .resizable()
        .aspectRatio(contentMode: .fill)
        .frame(
          width: width, height: height,
          alignment: isLeft ? .topLeading : .topTrailing
        )
        .clipped()
        .mask {
          LinearGradient(
            stops: isLeft
              ? [
                .init(color: .black, location: 0.0),
                .init(color: .black, location: 0.74),
                .init(color: .clear, location: 1.0),
              ]
              : [
                .init(color: .clear, location: 0.0),
                .init(color: .black, location: 0.26),
                .init(color: .black, location: 1.0),
              ],
            startPoint: .leading,
            endPoint: .trailing
          )
        }
    } else {
      Rectangle()
        .fill(theme.palette.curtainRed)
        .frame(width: fallbackWidth, height: height)
        .overlay(alignment: isLeft ? .trailing : .leading) {
          Rectangle()
            .fill(theme.palette.curtainShadow)
            .frame(width: theme.metrics.hairlineWidth)
        }
    }
  }
}

/// Reusable cotton-paper bottom sheet styling with crisp hairline outer stroke,
/// inner double-rule editorial border, subtle archival paper grain, and soft neutral drop shadow.
public struct EditorialPaperSheetModifier: ViewModifier {
  @Environment(\.surrealpolitikTheme) private var theme
  let shadowOpacity: Double
  let shadowRadius: CGFloat

  public init(shadowOpacity: Double = 0.08, shadowRadius: CGFloat = 14) {
    self.shadowOpacity = shadowOpacity
    self.shadowRadius = shadowRadius
  }

  public func body(content: Content) -> some View {
    let sheetShape = UnevenRoundedRectangle(
      topLeadingRadius: theme.metrics.sheetCornerRadius,
      bottomLeadingRadius: 0,
      bottomTrailingRadius: 0,
      topTrailingRadius: theme.metrics.sheetCornerRadius
    )
    let innerShape = UnevenRoundedRectangle(
      topLeadingRadius: max(0, theme.metrics.sheetCornerRadius - 3),
      bottomLeadingRadius: 0,
      bottomTrailingRadius: 0,
      topTrailingRadius: max(0, theme.metrics.sheetCornerRadius - 3)
    )

    content
      .background {
        ZStack {
          sheetShape
            .fill(theme.palette.vellumSheet)
            .shadow(color: .black.opacity(shadowOpacity), radius: shadowRadius, y: -4)

          if let grain = StageArtAsset.image(for: .cottonPaperGrain) {
            Image(uiImage: grain)
              .resizable(resizingMode: .tile)
              .opacity(theme.palette.paperGrainOpacity * 0.72)
              .clipShape(sheetShape)
              .allowsHitTesting(false)
          }

          sheetShape
            .stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth)

          innerShape
            .stroke(theme.palette.doubleRule.opacity(0.72), lineWidth: 0.75)
            .padding(.top, 3)
            .padding(.horizontal, 3)
        }
        .ignoresSafeArea(edges: .bottom)
      }
  }
}

/// Integrated cotton-paper Playbill Marquee header bar with double-rule bottom border.
/// Sits edge-to-edge under the top safe area so the proscenium arch, hanging crescent moon,
/// and tall candidate hats breathe cleanly below it without floating pills over the artwork.
public struct PlaybillMarqueeHeader<Leading: View, Center: View, Trailing: View>: View {
  public let maxContentWidth: CGFloat
  private let leading: Leading
  private let center: Center
  private let trailing: Trailing

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    maxContentWidth: CGFloat,
    @ViewBuilder leading: () -> Leading,
    @ViewBuilder center: () -> Center,
    @ViewBuilder trailing: () -> Trailing
  ) {
    self.maxContentWidth = maxContentWidth
    self.leading = leading()
    self.center = center()
    self.trailing = trailing()
  }

  public var body: some View {
    ZStack {
      center

      HStack(spacing: 8) {
        leading
        Spacer(minLength: 8)
        trailing
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 6)
    .frame(maxWidth: maxContentWidth, minHeight: 54)
    .frame(maxWidth: .infinity)
    .background {
      ZStack {
        theme.palette.vellumSheet
        if let grain = StageArtAsset.image(for: .cottonPaperGrain) {
          Image(uiImage: grain)
            .resizable(resizingMode: .tile)
            .opacity(theme.palette.paperGrainOpacity * 0.72)
            .allowsHitTesting(false)
        }
      }
      .ignoresSafeArea(edges: .top)
    }
    .overlay(alignment: .bottom) {
      VStack(spacing: 2) {
        Rectangle()
          .fill(theme.palette.doubleRule.opacity(0.75))
          .frame(height: 0.75)
        Rectangle()
          .fill(theme.palette.hairline)
          .frame(height: theme.metrics.hairlineWidth)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.large)
  }
}

/// Reusable pure-white floating editorial pill styling for top-bar chrome across all screens.
public struct EditorialPillStyle: ViewModifier {
  @Environment(\.surrealpolitikTheme) private var theme
  let isCircle: Bool

  public init(isCircle: Bool = false) {
    self.isCircle = isCircle
  }

  public func body(content: Content) -> some View {
    if isCircle {
      content
        .background(theme.palette.vellumElevated, in: Circle())
        .overlay(Circle().stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth))
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    } else {
      content
        .background(theme.palette.vellumElevated, in: Capsule())
        .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth))
        .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    }
  }
}

extension View {
  /// Applies the shared Fine Cotton Broadsheet double-rule paper sheet surface.
  public func editorialPaperSheet(
    shadowOpacity: Double = 0.08,
    shadowRadius: CGFloat = 14
  ) -> some View {
    modifier(EditorialPaperSheetModifier(shadowOpacity: shadowOpacity, shadowRadius: shadowRadius))
  }

  /// Applies the shared pure-white floating editorial paper pill chrome.
  public func editorialFloatingPill(isCircle: Bool = false) -> some View {
    modifier(EditorialPillStyle(isCircle: isCircle))
  }
}

/// Surreal 1920s comic-starburst point callout + orbiting dizzy stars & confetti motes on Reveal!
public struct RevealSurrealOverlay: View {
  public let winner: RelativeWinner
  public let deltaText: String
  public let avatarHeight: CGFloat
  public let isDarkBackdrop: Bool

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var appeared: Bool = false

  public init(
    winner: RelativeWinner,
    deltaText: String,
    avatarHeight: CGFloat = 380,
    isDarkBackdrop: Bool = false
  ) {
    self.winner = winner
    self.deltaText = deltaText
    self.avatarHeight = avatarHeight
    self.isDarkBackdrop = isDarkBackdrop
  }

  public var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let minBurstY: CGFloat = h < 520 ? 112 : 126
      let burstY = max(minBurstY, h - avatarHeight - 36)
      let dizzyY = max(minBurstY + 20, h - avatarHeight * 0.62)
      let tieY = max(minBurstY, h - avatarHeight * 0.86)

      ZStack {
        if winner == .none {
          Text("0.0")
            .font(.system(.title2, design: .serif, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(theme.palette.inkPrimary)
            .frame(width: 66, height: 66)
            .background(theme.palette.vellumElevated, in: Circle())
            .overlay(Circle().stroke(theme.palette.inkPrimary, lineWidth: 2))
            .shadow(color: .black.opacity(0.10), radius: 6, y: 3)
            .position(x: w * 0.5, y: tieY)
            .scaleEffect(appeared ? 1.0 : 0.72)
        } else {
          let isYou = winner == .you
          let burstX = isYou ? w * 0.34 : w * 0.66
          let dizzyX = isYou ? w * 0.70 : w * 0.30
          let accentColor = isYou ? theme.palette.winEmerald : theme.palette.loseCrimson

          ForEach(0..<8, id: \.self) { idx in
            let angle = Double(idx) * 0.78
            let dx = CGFloat(cos(angle)) * (w * 0.14)
            let dy = CGFloat(sin(angle)) * 26
            RoundedRectangle(cornerRadius: 2)
              .fill(confettiColor(idx))
              .frame(width: idx.isMultiple(of: 2) ? 9 : 6, height: 5)
              .rotationEffect(.degrees(Double(idx * 37) + (appeared ? 18 : 0)))
              .position(x: burstX + dx, y: max(minBurstY - 22, burstY - 26 + dy))
              .opacity(appeared ? 0.92 : 0)
          }

          ComicStarburstShape(points: 9, innerRatio: 0.64)
            .fill(isYou ? theme.palette.youGoldSurface : theme.palette.oppCobaltSurface)
            .overlay {
              ComicStarburstShape(points: 9, innerRatio: 0.64)
                .stroke(accentColor, lineWidth: 2.5)
            }
            .overlay {
              Text(deltaText)
                .font(.system(.headline, design: .serif, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(accentColor)
            }
            .frame(width: 80, height: 80)
            .position(x: burstX, y: burstY)
            .scaleEffect(appeared ? 1.0 : 0.55)
            .rotationEffect(.degrees(appeared ? -6 : -18))

          HStack(spacing: 10) {
            Image(systemName: "sparkle")
              .font(.system(size: 13, weight: .bold))
            Image(systemName: "star.fill")
              .font(.system(size: 14, weight: .bold))
            Image(systemName: "sparkle")
              .font(.system(size: 11, weight: .bold))
          }
          .foregroundStyle(
            isDarkBackdrop ? theme.palette.darkStageRevealStar : theme.palette.youGold
          )
          .shadow(
            color: (isDarkBackdrop ? Color.black : theme.palette.inkPrimary).opacity(
              isDarkBackdrop ? 0.65 : 0.25
            ),
            radius: isDarkBackdrop ? 3 : 1,
            y: 1
          )
          .position(x: dizzyX, y: dizzyY)
          .offset(y: appeared ? -3 : 3)
        }
      }
      .onAppear {
        if reduceMotion {
          appeared = true
        } else {
          withAnimation(.spring(response: 0.38, dampingFraction: 0.68)) {
            appeared = true
          }
        }
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private func confettiColor(_ index: Int) -> Color {
    switch index % 4 {
    case 0: theme.palette.youGold
    case 1: theme.palette.oppCobalt
    case 2: theme.palette.winEmerald
    default: theme.palette.loseCrimson
    }
  }
}

/// Engraved perspective floor strip anchored directly beneath full-body debaters
/// inside a stage viewport so every candidate's shoes and shadow rest squarely on the boards.
public struct StageFloorBand: View {
  public let height: CGFloat
  public let horizontalInset: CGFloat
  public let stageThemeId: String
  public let isFootlightsEnabled: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    height: CGFloat = 46,
    horizontalInset: CGFloat = 0,
    stageThemeId: String = StageCatalog.standardBroadsheetId,
    isFootlightsEnabled: Bool = false
  ) {
    self.height = height
    self.horizontalInset = horizontalInset
    self.stageThemeId = stageThemeId
    self.isFootlightsEnabled = isFootlightsEnabled
  }

  public var body: some View {
    let isOpera = stageThemeId == StageCatalog.midnightGrandOperaId

    ZStack(alignment: .bottom) {
      // Warm theatrical footlight up-glow anchored directly to the visible floorboards line
      if isFootlightsEnabled {
        LinearGradient(
          colors: [
            Color.clear,
            theme.palette.footlightGlowMid.opacity(isOpera ? 0.22 : 0.14),
            theme.palette.footlightGlowBase.opacity(isOpera ? 0.36 : 0.22),
          ],
          startPoint: .top,
          endPoint: .bottom
        )
        .frame(maxWidth: .infinity)
        .frame(height: height + 92)
        .padding(.horizontal, horizontalInset)
      }

      Group {
        if let floorImage = StageArtAsset.image(for: StageArtAsset.floor(for: stageThemeId)) {
          ZStack(alignment: .top) {
            Image(uiImage: floorImage)
              .resizable()
              .frame(maxWidth: .infinity)
              .frame(height: height)

            Rectangle()
              .fill(
                isOpera
                  ? theme.palette.operaBrassRule.opacity(0.55)
                  : theme.palette.stageBoardsLine.opacity(0.6)
              )
              .frame(height: theme.metrics.hairlineWidth)
          }
          .frame(height: height)
          .clipped()
          .padding(.horizontal, horizontalInset)
        } else {
          ZStack(alignment: .top) {
            LinearGradient(
              colors: [theme.palette.stageBoards, theme.palette.stageSunlitBottom],
              startPoint: .top,
              endPoint: .bottom
            )
            .frame(maxWidth: .infinity)
            .frame(height: height)

            Rectangle()
              .fill(theme.palette.stageBoardsLine)
              .frame(height: 1.5)
          }
          .padding(.horizontal, horizontalInset)
        }
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// Compact inline notice banner for persistence or gameplay errors across any screen.
public struct SurrealErrorBanner: View {
  public let message: String
  public let onDismiss: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(message: String, onDismiss: @escaping () -> Void) {
    self.message = message
    self.onDismiss = onDismiss
  }

  public var body: some View {
    HStack(spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.caption.weight(.bold))
        .foregroundStyle(theme.palette.loseCrimson)

      Text(message)
        .font(theme.typography.caption)
        .foregroundStyle(theme.palette.inkPrimary)
        .fixedSize(horizontal: false, vertical: true)

      Spacer(minLength: 4)

      Button {
        onDismiss()
      } label: {
        Text("OK")
          .font(theme.typography.jewelBadge)
          .foregroundStyle(theme.palette.inkPrimary)
          .frame(minWidth: theme.metrics.minTapTarget, minHeight: theme.metrics.minTapTarget)
          .background(theme.palette.vellumElevated, in: Capsule())
          .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: theme.metrics.hairlineWidth))
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Dismiss notice")
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 12))
    .overlay {
      RoundedRectangle(cornerRadius: 12)
        .stroke(theme.palette.loseCrimson.opacity(0.55), lineWidth: 1)
    }
    .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
    .accessibilityIdentifier("surreal.errorBanner")
  }
}

/// 9-point vintage comic starburst shape for Reveal point callouts.
nonisolated struct ComicStarburstShape: Shape {
  let points: Int
  let innerRatio: CGFloat

  func path(in rect: CGRect) -> Path {
    let center = CGPoint(x: rect.midX, y: rect.midY)
    let outerR = min(rect.width, rect.height) * 0.5
    let innerR = outerR * innerRatio
    var path = Path()
    let total = points * 2
    for i in 0..<total {
      let angle = (Double(i) / Double(total)) * (.pi * 2.0) - (.pi / 2.0)
      let r = i.isMultiple(of: 2) ? outerR : innerR
      let pt = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
      if i == 0 {
        path.move(to: pt)
      } else {
        path.addLine(to: pt)
      }
    }
    path.closeSubpath()
    return path
  }
}
