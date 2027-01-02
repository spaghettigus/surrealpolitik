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

  // Parlor Emerald Speakeasy theme parts (<= 1.2 MB combined)
  case speakeasyArch = "speakeasy_arch_top"
  case speakeasyCurtainLeft = "speakeasy_curtain_left"
  case speakeasyCurtainRight = "speakeasy_curtain_right"
  case speakeasyFloor = "speakeasy_floor_boards"

  // Midnight Grand Opera theme parts (<= 1.2 MB combined)
  case operaArch = "opera_arch_top"
  case operaCurtainLeft = "opera_curtain_left"
  case operaCurtainRight = "opera_curtain_right"
  case operaFloor = "opera_floor_boards"

  // Modular personal podiums (<= 80 KB each)
  case podiumBroadsheet = "podium_broadsheet_lectern"
  case podiumSpeakeasy = "podium_speakeasy_brass"
  case podiumOpera = "podium_grand_opera"
  // Party HQ Caucus Desk prop for Party Bosses (<= 80 KB)
  case podiumCaucusDesk = "podium_caucus_desk"

  /// Production byte ceiling per complete modular stage theme (1.2 MB).
  public static let maxThemeBytes = 1_200_000
  /// Production byte ceiling per individual stage backdrop/flat WebP (250 KB).
  public static let maxStageFlatBytes = 250_000
  /// Production byte ceiling per individual podium asset (80 KB).
  public static let maxPodiumBytes = 80_000

  public static let broadsheetThemeAssets: [StageArtAsset] = [
    .broadsheetArch, .broadsheetCurtainLeft, .broadsheetCurtainRight, .broadsheetFloor,
    .cottonPaperGrain,
  ]

  public static let speakeasyThemeAssets: [StageArtAsset] = [
    .speakeasyArch, .speakeasyCurtainLeft, .speakeasyCurtainRight, .speakeasyFloor,
  ]

  public static let operaThemeAssets: [StageArtAsset] = [
    .operaArch, .operaCurtainLeft, .operaCurtainRight, .operaFloor,
  ]

  public static let podiumAssets: [StageArtAsset] = [
    .podiumBroadsheet, .podiumSpeakeasy, .podiumOpera,
  ]

  private static let cache: NSCache<NSString, UIImage> = {
    let store = NSCache<NSString, UIImage>()
    store.countLimit = 20
    store.totalCostLimit = 28 * 1024 * 1024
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
    switch themeId {
    case StageCatalog.midnightGrandOperaId: .operaArch
    case StageCatalog.parlorEmeraldId: .speakeasyArch
    default: .broadsheetArch
    }
  }

  public static func curtainLeft(for themeId: String) -> StageArtAsset {
    switch themeId {
    case StageCatalog.midnightGrandOperaId: .operaCurtainLeft
    case StageCatalog.parlorEmeraldId: .speakeasyCurtainLeft
    default: .broadsheetCurtainLeft
    }
  }

  public static func curtainRight(for themeId: String) -> StageArtAsset {
    switch themeId {
    case StageCatalog.midnightGrandOperaId: .operaCurtainRight
    case StageCatalog.parlorEmeraldId: .speakeasyCurtainRight
    default: .broadsheetCurtainRight
    }
  }

  public static func floor(for themeId: String) -> StageArtAsset {
    switch themeId {
    case StageCatalog.midnightGrandOperaId: .operaFloor
    case StageCatalog.parlorEmeraldId: .speakeasyFloor
    default: .broadsheetFloor
    }
  }

  public static func podium(for podiumId: String) -> StageArtAsset {
    switch podiumId {
    case StageCatalog.grandOperaPodiumId: .podiumOpera
    case StageCatalog.speakeasyPodiumId: .podiumSpeakeasy
    default: .podiumBroadsheet
    }
  }
}

/// Native SwiftUI stage lighting & ambient ornament effects rendered on a 15 Hz periodic Canvas.
/// Enhances Standard Broadsheet (bobbing cutout moon/stars & brass starlight), Parlor Emerald
/// Speakeasy (flickering brass-caged gaslight sconces & filament twinkle), and Midnight Grand
/// Opera (chasing 1920s marquee bulbs & chandelier crystal glints), with optional reactive
/// podium apron accents on `convictionClash` and `pollSweep`. Halts automatically under
/// `accessibilityReduceMotion`, backgrounded `scenePhase`, or covered overlays (`isActive == false`).
public struct StageEffectsView: View {
  public let lightingId: String
  public let spotlightSide: TheaterStageBackdrop.SpotlightSide
  public let isDarkBackdrop: Bool
  public let isActive: Bool
  public let reactionAccent: StageGagKind?

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase

  public init(
    lightingId: String,
    spotlightSide: TheaterStageBackdrop.SpotlightSide,
    isDarkBackdrop: Bool,
    isActive: Bool = true,
    reactionAccent: StageGagKind? = nil
  ) {
    self.lightingId = lightingId
    self.spotlightSide = spotlightSide
    self.isDarkBackdrop = isDarkBackdrop
    self.isActive = isActive
    self.reactionAccent = reactionAccent
  }

  private var isFootlights: Bool {
    lightingId == StageCatalog.gildedFootlightsId
  }

  private var isGaslight: Bool {
    lightingId == StageCatalog.emeraldGaslightId
  }

  private var isAnimatedLighting: Bool {
    true
  }

  public var body: some View {
    Group {
      if isAnimatedLighting && !reduceMotion && isActive && scenePhase == .active {
        // Use a periodic 15 Hz cadence rather than `.animation` so gentle ambient flicker and
        // bobbing ornaments use half the CPU/battery and never starve UI accessibility quiescence.
        TimelineView(.periodic(from: .now, by: 1.0 / 15.0)) { context in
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
      // 1. Twin crossing Art Deco opera spotlight beams with gentle organic gaslight/footlight flicker
      let sway = sin(phase * 0.55) * 14.0
      let flicker = phase == 0 ? 1.0 : (0.94 + 0.06 * sin(phase * 4.3) + 0.03 * cos(phase * 7.1))
      drawCone(
        &ctx,
        topX: size.width * 0.18,
        bottomX: size.width * 0.34 + sway,
        size: size,
        opacity: (isDarkBackdrop ? 0.24 : 0.18) * flicker,
        color: theme.palette.footlightBeamGold
      )
      drawCone(
        &ctx,
        topX: size.width * 0.82,
        bottomX: size.width * 0.66 - sway,
        size: size,
        opacity: (isDarkBackdrop ? 0.24 : 0.18) * flicker,
        color: theme.palette.footlightBeamGold
      )

      // 1b. Five glowing miniature 1920s brass apron footlight bulbs along the floor horizon
      drawApronBulbs(
        in: &ctx,
        size: size,
        phase: phase,
        bulbColor: theme.palette.footlightMoteGold,
        haloColor: theme.palette.footlightBeamGold
      )

      // 1c. Classic 1920s movie-palace chasing warm-gold marquee bulbs & chandelier crystal glints
      drawOperaMarqueeBulbsAndChandelier(in: &ctx, size: size, phase: phase)

      // 2. Warm gilded mid-stage rim-blending wash behind dark-stage debaters so Option A
      //    2px archival paper cutout rims catch golden theater bounce light cinematically.
      if isDarkBackdrop {
        let rimBand = CGRect(
          x: 0, y: size.height * 0.20, width: size.width, height: size.height * 0.56)
        ctx.fill(
          Path(rimBand),
          with: .radialGradient(
            Gradient(colors: [
              theme.palette.footlightGlowMid.opacity(0.22),
              theme.palette.footlightBeamGold.opacity(0.09),
              Color.clear,
            ]),
            center: CGPoint(x: size.width * 0.5, y: size.height * 0.52),
            startRadius: 16,
            endRadius: max(size.width * 0.58, 240)
          )
        )
      }

      // 3. Slow drifting golden dust motes concentrated inside the visible upper stage area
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
    } else if isGaslight {
      // 1. Warm 1920s speakeasy emerald-amber gaslight sconce beams with soft flame flicker
      let sway = sin(phase * 0.42) * 11.0
      let flicker =
        phase == 0 ? 1.0 : (0.93 + 0.07 * sin(phase * 3.8 + 0.7) + 0.03 * sin(phase * 6.9))
      drawCone(
        &ctx,
        topX: size.width * 0.22,
        bottomX: size.width * 0.38 + sway,
        size: size,
        opacity: (isDarkBackdrop ? 0.22 : 0.16) * flicker,
        color: theme.palette.gaslightBeamEmerald
      )
      drawCone(
        &ctx,
        topX: size.width * 0.78,
        bottomX: size.width * 0.62 - sway,
        size: size,
        opacity: (isDarkBackdrop ? 0.22 : 0.16) * flicker,
        color: theme.palette.gaslightMoteChampagne
      )
      drawApronBulbs(
        in: &ctx,
        size: size,
        phase: phase,
        bulbColor: theme.palette.gaslightMoteChampagne,
        haloColor: theme.palette.gaslightBeamEmerald
      )

      // 1b. Twin warm flickering 1920s brass-caged speakeasy gaslight wall mantles
      drawSpeakeasyGaslightMantles(in: &ctx, size: size, phase: phase, flicker: flicker)

      // 2. Soft parlor sconce glow halo + warm champagne-emerald dark-stage rim-blending wash
      let glowRect = CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.68)
      ctx.fill(
        Path(glowRect),
        with: .radialGradient(
          Gradient(colors: [
            theme.palette.gaslightBeamEmerald.opacity(isDarkBackdrop ? 0.17 : 0.10),
            theme.palette.gaslightMoteChampagne.opacity(isDarkBackdrop ? 0.11 : 0.04),
            Color.clear,
          ]),
          center: CGPoint(x: size.width * 0.5, y: size.height * 0.34),
          startRadius: 10,
          endRadius: max(size.width * 0.58, 240)
        )
      )
      if isDarkBackdrop {
        let rimBand = CGRect(
          x: 0, y: size.height * 0.22, width: size.width, height: size.height * 0.54)
        ctx.fill(
          Path(rimBand),
          with: .radialGradient(
            Gradient(colors: [
              theme.palette.gaslightMoteChampagne.opacity(0.18),
              theme.palette.gaslightBeamEmerald.opacity(0.09),
              Color.clear,
            ]),
            center: CGPoint(x: size.width * 0.5, y: size.height * 0.52),
            startRadius: 14,
            endRadius: max(size.width * 0.56, 230)
          )
        )
      }

      let bubbleColor = theme.palette.gaslightMoteChampagne
      for idx in 0..<14 {
        let seed = Double(idx) * 1.4142135
        let baseX = (seed.truncatingRemainder(dividingBy: 1.0)) * 0.70 + 0.15
        let driftX = cos(phase * (0.34 + Double(idx % 3) * 0.08) + seed * 5.0) * 10.0
        let baseY = ((seed * 2.13).truncatingRemainder(dividingBy: 1.0)) * 0.44 + 0.08
        let riseY = (phase * (0.014 + Double(idx % 4) * 0.004) + baseY).truncatingRemainder(
          dividingBy: 0.46
        )
        let x = size.width * baseX + driftX
        let y = size.height * (0.58 - riseY)
        let radius = CGFloat(idx.isMultiple(of: 3) ? 2.6 : 1.7)
        let shimmer = 0.42 + 0.42 * (0.5 + 0.5 * sin(phase * 1.6 + seed * 8.0))
        let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
        if idx.isMultiple(of: 3) {
          ctx.stroke(
            Path(ellipseIn: rect),
            with: .color(bubbleColor.opacity(shimmer)),
            lineWidth: 1.0
          )
        } else {
          ctx.fill(Path(ellipseIn: rect), with: .color(bubbleColor.opacity(shimmer)))
        }
      }
    } else {
      // Standard Broadsheet (Parlor Daylight): gently bobbing cutout moon/stars on fine strings,
      // soft twinkling brass starlight glints, and warm balanced victory spotlight on `.result`.
      drawBroadsheetOrnaments(in: &ctx, size: size, phase: phase)

      if isDarkBackdrop {
        // Static moonlit opera/parlor ambient wash + subtle warm mid-stage rim bounce so Option A
        // paper cutout characters blend softly even when Parlor Daylight is chosen on dark stages.
        let ambientRect = CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.72)
        ctx.fill(
          Path(ambientRect),
          with: .radialGradient(
            Gradient(colors: [
              theme.palette.operaDaylightAmbient.opacity(0.18),
              theme.palette.footlightGlowMid.opacity(0.09),
              Color.clear,
            ]),
            center: CGPoint(x: size.width * 0.5, y: size.height * 0.36),
            startRadius: 14,
            endRadius: max(size.width * 0.60, 250)
          )
        )
      }
    }

    // 3. Optional reactive podium apron flash & paper-mote swell for Conviction Clash / Poll Sweep
    if let reactionAccent,
      reactionAccent == .convictionClash || reactionAccent == .pollSweep
    {
      drawReactiveApronAccent(reactionAccent, in: &ctx, size: size, phase: phase)
    }

    // 4. Semantic reveal / solo spotlight cone
    switch spotlightSide {
    case .balanced:
      if !isFootlights && !isGaslight {
        // Tasteful warm victory spotlight balance across center stage (e.g. MatchResultView)
        let balanceRect = CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.78)
        let shimmer = phase == 0 ? 1.0 : (0.94 + 0.06 * sin(phase * 1.1))
        ctx.fill(
          Path(balanceRect),
          with: .radialGradient(
            Gradient(colors: [
              theme.palette.spotlightWarm.opacity((isDarkBackdrop ? 0.16 : 0.24) * shimmer),
              theme.palette.footlightBeamGold.opacity((isDarkBackdrop ? 0.07 : 0.08) * shimmer),
              Color.clear,
            ]),
            center: CGPoint(x: size.width * 0.5, y: size.height * 0.38),
            startRadius: 18,
            endRadius: max(size.width * 0.54, 220)
          )
        )
      }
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

  private func drawApronBulbs(
    in ctx: inout GraphicsContext,
    size: CGSize,
    phase: Double,
    bulbColor: Color,
    haloColor: Color
  ) {
    let count = 5
    let y = size.height * 0.90
    for idx in 0..<count {
      let t = Double(idx + 1) / Double(count + 1)
      let x = size.width * (0.14 + t * 0.72)
      let pulse = phase == 0 ? 1.0 : (0.86 + 0.14 * sin(phase * 3.4 + Double(idx) * 1.45))
      let haloR: CGFloat = 18 * CGFloat(pulse)
      let haloRect = CGRect(x: x - haloR, y: y - haloR, width: haloR * 2, height: haloR * 2)
      ctx.fill(
        Path(ellipseIn: haloRect),
        with: .radialGradient(
          Gradient(colors: [
            bulbColor.opacity((isDarkBackdrop ? 0.44 : 0.28) * pulse),
            haloColor.opacity((isDarkBackdrop ? 0.18 : 0.10) * pulse),
            Color.clear,
          ]),
          center: CGPoint(x: x, y: y),
          startRadius: 1,
          endRadius: haloR
        )
      )
      let hoodRect = CGRect(x: x - 5.5, y: y - 3.5, width: 11, height: 7)
      ctx.fill(Path(ellipseIn: hoodRect), with: .color(theme.palette.brassGoldDeep.opacity(0.82)))
      let coreRect = CGRect(x: x - 3.0, y: y - 2.6, width: 6, height: 5.2)
      ctx.fill(Path(ellipseIn: coreRect), with: .color(bulbColor.opacity(0.92)))
    }
  }

  private func drawSpeakeasyGaslightMantles(
    in ctx: inout GraphicsContext,
    size: CGSize,
    phase: Double,
    flicker: Double
  ) {
    let positions: [CGPoint] = [
      CGPoint(x: size.width * 0.08, y: size.height * 0.25),
      CGPoint(x: size.width * 0.92, y: size.height * 0.25),
    ]
    for (idx, pt) in positions.enumerated() {
      let localFlicker =
        phase == 0
        ? 1.0
        : (flicker * (0.94 + 0.06 * sin(phase * 5.2 + Double(idx) * 2.1)))
      let haloR: CGFloat = 32 * CGFloat(localFlicker)
      ctx.fill(
        Path(
          ellipseIn: CGRect(x: pt.x - haloR, y: pt.y - haloR, width: haloR * 2, height: haloR * 2)),
        with: .radialGradient(
          Gradient(colors: [
            theme.palette.gaslightMoteChampagne.opacity(0.46 * localFlicker),
            theme.palette.gaslightBeamEmerald.opacity(0.20 * localFlicker),
            Color.clear,
          ]),
          center: pt,
          startRadius: 2,
          endRadius: haloR
        )
      )
      // Miniature 1920s brass-caged glass mantle globe + warm-amber glowing filament twinkle core
      let cage = CGRect(x: pt.x - 6.5, y: pt.y - 8.5, width: 13, height: 17)
      ctx.fill(
        Path(ellipseIn: cage),
        with: .color(theme.palette.gaslightMoteChampagne.opacity(0.88 * localFlicker))
      )
      // Subtle warm-amber inner filament arc & twinkle halo bloom
      let filamentPulse =
        phase == 0 ? 1.0 : (0.76 + 0.24 * (0.5 + 0.5 * sin(phase * 8.4 + Double(idx) * 2.7)))
      let filamentCore = CGRect(x: pt.x - 3.0, y: pt.y - 4.0, width: 6.0, height: 8.0)
      ctx.fill(
        Path(ellipseIn: filamentCore),
        with: .color(theme.palette.footlightMoteGold.opacity(0.95 * filamentPulse))
      )
      ctx.stroke(Path(ellipseIn: cage), with: .color(theme.palette.brassGoldDeep), lineWidth: 1.5)
      let cap = CGRect(x: pt.x - 5.5, y: pt.y - 11, width: 11, height: 3.6)
      ctx.fill(Path(roundedRect: cap, cornerRadius: 1.5), with: .color(theme.palette.brassGoldDeep))
      let base = CGRect(x: pt.x - 5.0, y: pt.y + 7.5, width: 10, height: 3.5)
      ctx.fill(
        Path(roundedRect: base, cornerRadius: 1.5), with: .color(theme.palette.brassGoldDeep))

      // Delicate warm-amber filament twinkle glint hovering near each sconce
      let glintAlpha =
        phase == 0 ? 0.58 : (0.35 + 0.55 * (0.5 + 0.5 * sin(phase * 3.1 + Double(idx) * 1.9)))
      drawFourPointGlint(
        in: &ctx,
        center: CGPoint(x: pt.x + (idx == 0 ? 11 : -11), y: pt.y - 12),
        radius: 5.0,
        color: theme.palette.footlightMoteGold.opacity(glintAlpha)
      )
    }
  }

  /// Standard Broadsheet: gently bobbing cutout moon & stars on fine ink strings + twinkling brass starlight.
  private func drawBroadsheetOrnaments(
    in ctx: inout GraphicsContext,
    size: CGSize,
    phase: Double
  ) {
    // Flanking hanging ornament positions (leaving central sign band 0.34..0.66 cleanly unobstructed)
    let hangers: [(xFrac: CGFloat, dropFrac: CGFloat, isMoon: Bool)] = [
      (0.21, 0.21, false),
      (0.30, 0.25, true),
      (0.70, 0.24, false),
      (0.79, 0.19, false),
    ]
    let stringColor = theme.palette.inkMuted.opacity(isDarkBackdrop ? 0.45 : 0.34)
    let brassFill = theme.palette.footlightMoteGold.opacity(isDarkBackdrop ? 0.88 : 0.72)
    let brassInk = theme.palette.brassGoldDeep.opacity(isDarkBackdrop ? 0.85 : 0.65)

    for (idx, h) in hangers.enumerated() {
      let anchorX = size.width * h.xFrac
      let swayX =
        phase == 0
        ? 0.0 : CGFloat(sin(phase * (0.72 + Double(idx) * 0.14) + Double(idx) * 1.7)) * 3.5
      let bobY =
        phase == 0
        ? 0.0 : CGFloat(cos(phase * (0.86 + Double(idx) * 0.11) + Double(idx) * 1.3)) * 2.2
      let tip = CGPoint(x: anchorX + swayX, y: size.height * h.dropFrac + bobY)

      // Fine theatrical suspension twine from top valance
      var twine = Path()
      twine.move(to: CGPoint(x: anchorX, y: size.height * 0.05))
      twine.addLine(to: tip)
      ctx.stroke(twine, with: .color(stringColor), lineWidth: 0.9)

      if h.isMoon {
        // Cutout brass crescent moon
        let r: CGFloat = 7.5
        var moon = Path()
        moon.addArc(
          center: tip,
          radius: r,
          startAngle: .degrees(32),
          endAngle: .degrees(328),
          clockwise: false
        )
        moon.addArc(
          center: CGPoint(x: tip.x + 3.6, y: tip.y - 1.2),
          radius: r * 0.82,
          startAngle: .degrees(302),
          endAngle: .degrees(58),
          clockwise: true
        )
        moon.closeSubpath()
        ctx.fill(moon, with: .color(brassFill))
        ctx.stroke(moon, with: .color(brassInk), lineWidth: 1.0)
      } else {
        // Hand-cutout twinkling 4-point brass starlight
        let twinkle =
          phase == 0 ? 0.78 : (0.52 + 0.44 * (0.5 + 0.5 * sin(phase * 1.9 + Double(idx) * 2.1)))
        drawFourPointGlint(
          in: &ctx,
          center: tip,
          radius: 6.2,
          color: theme.palette.footlightMoteGold.opacity(twinkle),
          strokeColor: brassInk.opacity(twinkle * 0.85)
        )
      }
    }

    // Soft twinkling upper-sky brass starlight glints
    let glints: [(CGFloat, CGFloat)] = [
      (0.16, 0.14), (0.26, 0.12), (0.74, 0.13), (0.84, 0.16),
    ]
    for (idx, g) in glints.enumerated() {
      let pt = CGPoint(x: size.width * g.0, y: size.height * g.1)
      let twinkle =
        phase == 0 ? 0.42 : (0.22 + 0.52 * (0.5 + 0.5 * sin(phase * 2.2 + Double(idx) * 1.9)))
      drawFourPointGlint(
        in: &ctx,
        center: pt,
        radius: 3.8,
        color: theme.palette.footlightMoteGold.opacity(twinkle)
      )
    }
  }

  /// Midnight Grand Opera: chasing 1920s movie-palace marquee bulbs & chandelier crystal glints.
  private func drawOperaMarqueeBulbsAndChandelier(
    in ctx: inout GraphicsContext,
    size: CGSize,
    phase: Double
  ) {
    // 1. Chasing warm-gold marquee bulbs curving cleanly along the left & right proscenium arch
    let archBulbs: [(CGFloat, CGFloat)] = [
      (0.08, 0.18), (0.12, 0.13), (0.17, 0.095), (0.23, 0.075), (0.29, 0.065),
      (0.71, 0.065), (0.77, 0.075), (0.83, 0.095), (0.88, 0.13), (0.92, 0.18),
    ]
    for (idx, b) in archBulbs.enumerated() {
      let pt = CGPoint(x: size.width * b.0, y: size.height * b.1)
      // Alternating 2-phase movie-palace warm incandescent marquee chase
      let chase =
        phase == 0
        ? 0.84
        : (0.42 + 0.58 * (0.5 + 0.5 * sin(phase * 3.8 - Double(idx) * .pi * 0.65)))
      let haloR: CGFloat = 11.5 * CGFloat(0.75 + 0.25 * chase)
      ctx.fill(
        Path(
          ellipseIn: CGRect(x: pt.x - haloR, y: pt.y - haloR, width: haloR * 2, height: haloR * 2)
        ),
        with: .radialGradient(
          Gradient(colors: [
            theme.palette.footlightMoteGold.opacity(0.54 * chase),
            theme.palette.footlightBeamGold.opacity(0.22 * chase),
            Color.clear,
          ]),
          center: pt,
          startRadius: 1,
          endRadius: haloR
        )
      )
      let bezel = CGRect(x: pt.x - 3.6, y: pt.y - 3.6, width: 7.2, height: 7.2)
      ctx.fill(Path(ellipseIn: bezel), with: .color(theme.palette.brassGoldDeep.opacity(0.85)))
      let core = CGRect(x: pt.x - 2.3, y: pt.y - 2.3, width: 4.6, height: 4.6)
      ctx.fill(
        Path(ellipseIn: core),
        with: .color(theme.palette.footlightMoteGold.opacity(0.55 + 0.45 * chase))
      )
    }

    // 2. Shimmering chandelier crystal glints along upper velvet valance
    let crystals: [(CGFloat, CGFloat)] = [
      (0.20, 0.16), (0.28, 0.14), (0.34, 0.17),
      (0.66, 0.17), (0.72, 0.14), (0.80, 0.16),
    ]
    for (idx, c) in crystals.enumerated() {
      let pt = CGPoint(x: size.width * c.0, y: size.height * c.1)
      let shimmer =
        phase == 0 ? 0.56 : (0.24 + 0.72 * (0.5 + 0.5 * sin(phase * 2.9 + Double(idx) * 1.65)))
      drawFourPointGlint(
        in: &ctx,
        center: pt,
        radius: CGFloat(4.2 + 1.8 * shimmer),
        color: theme.palette.vellumElevated.opacity(shimmer * 0.92),
        strokeColor: theme.palette.footlightMoteGold.opacity(shimmer * 0.65)
      )
    }
  }

  private func drawReactiveApronAccent(
    _ kind: StageGagKind,
    in ctx: inout GraphicsContext,
    size: CGSize,
    phase: Double
  ) {
    let pulse = phase == 0 ? 0.85 : (0.72 + 0.28 * (0.5 + 0.5 * sin(phase * 5.2)))
    let isSweep = kind == .pollSweep
    let glowColor =
      isSweep
      ? theme.palette.footlightMoteGold
      : (isDarkBackdrop ? theme.palette.brassGoldBright : theme.palette.youGold)

    // Twin warm reactive podium apron halos behind left & right debate lecterns
    for xFrac in [CGFloat(0.22), CGFloat(0.78)] {
      let center = CGPoint(x: size.width * xFrac, y: size.height * 0.82)
      let radius = max(56, size.width * (isSweep ? 0.26 : 0.20)) * CGFloat(pulse)
      ctx.fill(
        Path(
          ellipseIn: CGRect(
            x: center.x - radius, y: center.y - radius * 0.72,
            width: radius * 2, height: radius * 1.44)
        ),
        with: .radialGradient(
          Gradient(colors: [
            glowColor.opacity((isDarkBackdrop ? 0.34 : 0.24) * pulse),
            theme.palette.footlightBeamGold.opacity((isDarkBackdrop ? 0.14 : 0.09) * pulse),
            Color.clear,
          ]),
          center: center,
          startRadius: 4,
          endRadius: radius
        )
      )
    }

    // Subtle rising archival paper-spark flecks along the lower apron
    let speckCount = isSweep ? 10 : 6
    for idx in 0..<speckCount {
      let seed = Double(idx) * 1.913
      let baseX =
        (idx.isMultiple(of: 2) ? 0.18 : 0.74) + (seed.truncatingRemainder(dividingBy: 0.12))
      let driftX = phase == 0 ? 0.0 : sin(phase * 2.4 + seed * 5.0) * 8.0
      let rise =
        phase == 0
        ? 0.05 * Double(idx % 3) : (phase * 0.12 + seed).truncatingRemainder(dividingBy: 0.18)
      let pt = CGPoint(x: size.width * baseX + driftX, y: size.height * (0.86 - rise))
      let speck = CGRect(x: pt.x - 2.6, y: pt.y - 1.8, width: 5.2, height: 3.6)
      ctx.fill(
        Path(speck),
        with: .color(
          (idx.isMultiple(of: 3) ? glowColor : theme.palette.vellumElevated)
            .opacity(0.68 * pulse)
        )
      )
    }
  }

  private func drawFourPointGlint(
    in ctx: inout GraphicsContext,
    center: CGPoint,
    radius: CGFloat,
    color: Color,
    strokeColor: Color? = nil
  ) {
    let inner = radius * 0.28
    var star = Path()
    for i in 0..<8 {
      let ang = Double(i) * (.pi / 4.0) - .pi / 2.0
      let r = i.isMultiple(of: 2) ? radius : inner
      let p = CGPoint(x: center.x + CGFloat(cos(ang)) * r, y: center.y + CGFloat(sin(ang)) * r)
      if i == 0 {
        star.move(to: p)
      } else {
        star.addLine(to: p)
      }
    }
    star.closeSubpath()
    ctx.fill(star, with: .color(color))
    if let strokeColor {
      ctx.stroke(star, with: .color(strokeColor), lineWidth: 0.9)
    }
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
        ZStack(alignment: .bottom) {
          // Grounded Plane-5 floor contact shadow so every hand-inked podium plants solidly on the boards
          Ellipse()
            .fill(Color.black.opacity(0.28))
            .frame(width: height * 0.78, height: max(8, height * 0.13))
            .blur(radius: 3.0)
            .offset(y: max(1, height * 0.02))

          Image(uiImage: img)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(height: height)
        }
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
      // Slimmer wing drapes tucked cleanly into the outer proscenium wings BEHIND the stage apron & avatars
      // so wide emotes (Charleston, Inaugural Salute gavel) clear the drapes cleanly on SE 375pt & Phone 390pt.
      let curtainW: CGFloat =
        isRegular ? min(w * 0.15, 144) : (w < 380 ? w * 0.145 : w * 0.155)
      let resolvedFloorH = floorHeight ?? max(180, h * 0.24)
      let curtainTopOffset = archHeight * 0.56
      // Plane 3 horizon clip: flanking curtains terminate cleanly at the StageFloorBand top horizon seam
      // (with a tiny 4pt overlap tucked behind the opaque top rail) and never soft-fade or bleed below boards.
      let curtainHeight: CGFloat =
        if let explicitFloorH = floorHeight {
          max(0, h - explicitFloorH - curtainTopOffset + 4)
        } else if showBoardFloor {
          max(0, h - resolvedFloorH - curtainTopOffset + 4)
        } else if route == .debate || route == .reveal {
          max(
            0,
            h - (isRegular ? max(180, h * 0.36) : max(172, h * 0.30)) - curtainTopOffset + 10
          )
        } else {
          max(0, h - curtainTopOffset)
        }
      let curtainFallbackW = theme.curtainWidth(for: route, containerWidth: w)
      let isDark = resolvedTheme.isDarkBackdrop
      let isSpeakeasy = resolvedTheme.id == StageCatalog.parlorEmeraldId
      let curtainDyeRGB = stageLook.resolvedCurtainRGB

      ZStack(alignment: .top) {
        // 1. Modular backdrop base gradient (Broadsheet paper, Parlor Emerald Speakeasy, or Midnight Grand Opera)
        if isSpeakeasy {
          LinearGradient(
            colors: [
              theme.palette.speakeasyTop,
              theme.palette.speakeasyMid,
              theme.palette.speakeasyBottom,
            ],
            startPoint: .top,
            endPoint: .bottom
          )
        } else if isDark {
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
        //    (Option A physical paper-theater cardstock texture across both light and dark theaters)
        if let grain = StageArtAsset.image(for: .cottonPaperGrain) {
          Image(uiImage: grain)
            .resizable(resizingMode: .tile)
            .blendMode(isDark ? .softLight : .normal)
            .opacity(
              isDark ? theme.palette.paperGrainOpacity * 0.42 : theme.palette.paperGrainOpacity
            )
            .allowsHitTesting(false)
        }

        // 3. Native SwiftUI lighting & atmospheric effects (spotlights, footlights, gaslight, motes)
        StageEffectsView(
          lightingId: stageLook.resolvedLightingForRendering.id,
          spotlightSide: spotlightSide,
          isDarkBackdrop: isDark,
          isActive: isActive
        )

        // 4. Tucked-back wing curtains flanking left & right edges BEHIND the stage floor apron & avatars
        HStack(alignment: .top, spacing: 0) {
          modularCurtain(
            asset: StageArtAsset.curtainLeft(for: resolvedTheme.id),
            isLeft: true,
            width: curtainW,
            height: curtainHeight,
            fallbackWidth: curtainFallbackW,
            isDarkBase: isDark,
            curtainDyeRGB: curtainDyeRGB
          )
          Spacer(minLength: 0)
          modularCurtain(
            asset: StageArtAsset.curtainRight(for: resolvedTheme.id),
            isLeft: false,
            width: curtainW,
            height: curtainHeight,
            fallbackWidth: curtainFallbackW,
            isDarkBase: isDark,
            curtainDyeRGB: curtainDyeRGB
          )
        }
        .padding(.top, curtainTopOffset)
        .allowsHitTesting(false)

        // 5. Hand-etched Art Deco proscenium arch with cohesive outer-wing dye glaze (center moon/stars stay clean!)
        if let arch = StageArtAsset.image(for: StageArtAsset.arch(for: resolvedTheme.id)) {
          let archImage = Image(uiImage: arch)
            .resizable()
            .frame(width: w, height: archHeight, alignment: .top)

          Group {
            if let curtainDyeRGB {
              let dye = theme.palette.color(forRGB: curtainDyeRGB)
              let isDarkDye = TintGamut.curtainUsesLightInk(for: curtainDyeRGB)
              ZStack {
                archImage
                // Seamless matching watercolor glaze on outer left/right arch swags only (center moon stays bright)
                dye
                  .frame(width: w, height: archHeight)
                  .opacity(isDark ? (isDarkDye ? 0.56 : 0.42) : (isDarkDye ? 0.72 : 0.55))
                  .blendMode(isDark && !isDarkDye ? .softLight : .multiply)
                  .mask {
                    HStack(spacing: 0) {
                      LinearGradient(
                        stops: [
                          .init(color: .black, location: 0.0),
                          .init(color: .black.opacity(0.85), location: 0.55),
                          .init(color: .clear, location: 1.0),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                      )
                      .frame(width: w * 0.30)
                      Spacer(minLength: 0)
                      LinearGradient(
                        stops: [
                          .init(color: .clear, location: 0.0),
                          .init(color: .black.opacity(0.85), location: 0.45),
                          .init(color: .black, location: 1.0),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                      )
                      .frame(width: w * 0.30)
                    }
                    .frame(width: w, height: archHeight)
                  }
                  .mask(archImage)
              }
              .compositingGroup()
            } else {
              archImage
            }
          }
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
          // Subtle Option A toy-theater cardstock cast shadow separating the deckled arch from the sky
          .shadow(color: Color.black.opacity(isDark ? 0.42 : 0.14), radius: 7, y: 4)
          .allowsHitTesting(false)
        } else {
          Rectangle()
            .fill(
              curtainDyeRGB.map { theme.palette.color(forRGB: $0) } ?? theme.palette.curtainRed
            )
            .frame(width: w, height: archHeight * 0.5)
            .overlay(alignment: .bottom) {
              Rectangle()
                .fill(theme.palette.hairline)
                .frame(height: theme.metrics.hairlineWidth)
            }
        }

        // 6. Full-bleed engraved stage floorboards IN FRONT OF the tucked-back curtains (when enabled on backdrop)
        if showBoardFloor {
          VStack(spacing: 0) {
            Spacer(minLength: 0)
            StageFloorBand(
              height: resolvedFloorH,
              horizontalInset: 0,
              stageThemeId: resolvedTheme.id,
              isFootlightsEnabled: stageLook.resolvedLightingForRendering.id
                == StageCatalog.gildedFootlightsId,
              lightingId: stageLook.resolvedLightingForRendering.id
            )
          }
        }

        // 7. Compact rival Debate Sign Style showcase preview inside CandidateShowcaseSheet
        //    (uniquely calls TheaterStageBackdrop with route == .customizer && ignoresTopSafeArea)
        if route == .customizer && ignoresTopSafeArea {
          StageSignBannerView(
            signStyleId: stageLook.resolvedSignStyleForRendering.id,
            title: stageLook.resolvedSignStyleForRendering.shortLabel.uppercased(),
            curtainColor: curtainDyeRGB,
            isDarkBackdrop: isDark,
            compact: true
          )
          .scaleEffect(0.84, anchor: .top)
          .padding(.horizontal, max(24, curtainW + 6))
          .padding(.top, 10)
          .allowsHitTesting(false)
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
    fallbackWidth: CGFloat,
    isDarkBase: Bool,
    curtainDyeRGB: Int?
  ) -> some View {
    if let img = StageArtAsset.image(for: asset) {
      let baseCurtain = Image(uiImage: img)
        .resizable()
        .aspectRatio(contentMode: .fill)
        .frame(
          width: width, height: height,
          alignment: isLeft ? .topLeading : .topTrailing
        )
        .clipped()

      Group {
        if let curtainDyeRGB {
          let dye = theme.palette.color(forRGB: curtainDyeRGB)
          let isDarkDye = TintGamut.curtainUsesLightInk(for: curtainDyeRGB)
          ZStack {
            // Preserve crisp hand-inked creases while gently lifting dark velvet so gouache dye reads rich & clean
            baseCurtain
              .saturation(0.14)
              .brightness(isDarkBase ? (isDarkDye ? 0.22 : 0.42) : 0.02)
              .contrast(isDarkBase ? 1.12 : 1.04)

            // Painterly watercolor/velvet dye glaze preserving paper highlights & linework
            dye
              .frame(width: width, height: height)
              .opacity(isDarkDye ? 0.84 : 0.74)
              .blendMode(.multiply)
              .mask(baseCurtain)

            // 3D cylindrical theatrical fold shading: deeper wing shadow, warm highlight crest, recessed inner tuck
            LinearGradient(
              stops: isLeft
                ? [
                  .init(color: Color.black.opacity(0.28), location: 0.0),
                  .init(color: Color.white.opacity(isDarkDye ? 0.14 : 0.10), location: 0.42),
                  .init(color: Color.black.opacity(0.18), location: 0.82),
                  .init(color: Color.black.opacity(0.0), location: 1.0),
                ]
                : [
                  .init(color: Color.black.opacity(0.0), location: 0.0),
                  .init(color: Color.black.opacity(0.18), location: 0.18),
                  .init(color: Color.white.opacity(isDarkDye ? 0.14 : 0.10), location: 0.58),
                  .init(color: Color.black.opacity(0.28), location: 1.0),
                ],
              startPoint: .leading,
              endPoint: .trailing
            )
            .frame(width: width, height: height)
            .blendMode(.softLight)
            .mask(baseCurtain)
          }
          .compositingGroup()
        } else {
          ZStack {
            baseCurtain
            // Subtle 3D wing depth gradient so even native drapes curve naturally behind the stage apron
            LinearGradient(
              stops: isLeft
                ? [
                  .init(color: Color.black.opacity(isDarkBase ? 0.22 : 0.10), location: 0.0),
                  .init(color: Color.clear, location: 0.50),
                  .init(color: Color.black.opacity(isDarkBase ? 0.16 : 0.06), location: 0.88),
                  .init(color: Color.clear, location: 1.0),
                ]
                : [
                  .init(color: Color.clear, location: 0.0),
                  .init(color: Color.black.opacity(isDarkBase ? 0.16 : 0.06), location: 0.12),
                  .init(color: Color.clear, location: 0.50),
                  .init(color: Color.black.opacity(isDarkBase ? 0.22 : 0.10), location: 1.0),
                ],
              startPoint: .leading,
              endPoint: .trailing
            )
            .frame(width: width, height: height)
            .mask(baseCurtain)
          }
          .compositingGroup()
        }
      }
      .mask {
        // Horizontal wing tuck only — vertical bottom clips cleanly at the StageFloorBand horizon seam
        // (zero ghostly vertical fade floating above or bleeding past the floorboards).
        LinearGradient(
          stops: isLeft
            ? [
              .init(color: .black, location: 0.0),
              .init(color: .black, location: 0.72),
              .init(color: .clear, location: 1.0),
            ]
            : [
              .init(color: .clear, location: 0.0),
              .init(color: .black, location: 0.28),
              .init(color: .black, location: 1.0),
            ],
          startPoint: .leading,
          endPoint: .trailing
        )
      }
    } else {
      Rectangle()
        .fill(curtainDyeRGB.map { theme.palette.color(forRGB: $0) } ?? theme.palette.curtainRed)
        .frame(width: fallbackWidth, height: height)
        .overlay(alignment: isLeft ? .trailing : .leading) {
          Rectangle()
            .fill(theme.palette.curtainShadow)
            .frame(width: theme.metrics.hairlineWidth)
        }
    }
  }
}

/// Reusable unlockable Debate Sign & Banner chrome (`hanging_sign`, `expanding_curtain`,
/// `marquee_banner`) powered directly by `StageLook.signStyleId` and `StageLook.curtainColor`.
/// Guarantees strict WCAG AAA (`>= 7.0:1`) contrast across every native and custom dyed curtain.
public struct StageSignBannerView: View {
  public let signStyleId: String
  public let title: String
  public let subtitle: String?
  public let curtainColor: Int?
  public let isDarkBackdrop: Bool
  public let compact: Bool

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    signStyleId: String = StageCatalog.hangingSignId,
    title: String,
    subtitle: String? = nil,
    curtainColor: Int? = nil,
    isDarkBackdrop: Bool = false,
    compact: Bool = false
  ) {
    self.signStyleId = signStyleId
    self.title = title
    self.subtitle = subtitle
    self.curtainColor = curtainColor
    self.isDarkBackdrop = isDarkBackdrop
    self.compact = compact
  }

  private var clampedCurtainRGB: Int? {
    curtainColor.map { TintGamut.clampCurtainRGB($0) }
  }

  private var resolvedStyleId: String {
    StageCatalog.signStyle(id: signStyleId)?.id ?? StageCatalog.hangingSignId
  }

  public var body: some View {
    let styleItem = StageCatalog.signStyle(id: resolvedStyleId) ?? StageCatalog.allSignStyles[0]

    Group {
      switch resolvedStyleId {
      case StageCatalog.expandingCurtainSignId:
        expandingCurtainBanner
      case StageCatalog.marqueeBannerSignId:
        marqueeRibbonBanner
      default:
        hangingPlacardBanner
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel(
      subtitle.map { "\(styleItem.displayName): \(title), \($0)" }
        ?? "\(styleItem.displayName): \(title)"
    )
    .accessibilityIdentifier("stage.signBanner.\(resolvedStyleId)")
  }

  private var bannerFill: Color {
    if let rgb = clampedCurtainRGB {
      return theme.palette.color(forRGB: rgb)
    }
    switch resolvedStyleId {
    case StageCatalog.expandingCurtainSignId:
      return isDarkBackdrop ? theme.palette.speakeasyMid : theme.palette.hudEspresso
    case StageCatalog.marqueeBannerSignId:
      return theme.palette.hudEspresso
    default:
      return theme.palette.vellumElevated
    }
  }

  private var bannerInk: Color {
    if let rgb = clampedCurtainRGB {
      return theme.palette.curtainContrastingInk(forRGB: rgb)
    }
    switch resolvedStyleId {
    case StageCatalog.expandingCurtainSignId:
      return isDarkBackdrop
        ? theme.palette.color(forRGB: TintGamut.curtainLightInkRGB) : theme.palette.inkOnDark
    case StageCatalog.marqueeBannerSignId:
      return theme.palette.inkOnDark
    default:
      return theme.palette.inkPrimary
    }
  }

  private var bannerRule: Color {
    if let rgb = clampedCurtainRGB {
      return TintGamut.curtainUsesLightInk(for: rgb)
        ? theme.palette.operaBrassRule : theme.palette.hudEspresso.opacity(0.65)
    }
    switch resolvedStyleId {
    case StageCatalog.expandingCurtainSignId, StageCatalog.marqueeBannerSignId:
      return theme.palette.operaBrassRule
    default:
      return theme.palette.doubleRule
    }
  }

  // Style 1 (Free Base): Brass-roped notched vaudeville placard (Concept B)
  private var hangingPlacardBanner: some View {
    let ropeH: CGFloat = compact ? 9 : 12
    let studInset: CGFloat = compact ? 16 : 24

    return
      bannerTextStack
      .padding(.horizontal, compact ? 14 : 18)
      .padding(.vertical, compact ? 5 : 7)
      .background(bannerFill, in: StageNotchedPlacardShape(notch: compact ? 5 : 7))
      .overlay {
        StageNotchedPlacardShape(notch: compact ? 5 : 7)
          .stroke(bannerRule, lineWidth: 1.4)
      }
      .overlay {
        StageNotchedPlacardShape(notch: compact ? 4 : 5.5)
          .stroke(bannerRule.opacity(0.65), lineWidth: 0.75)
          .padding(3)
      }
      .overlay(alignment: .topLeading) {
        VStack(spacing: 0) {
          Rectangle()
            .fill(theme.palette.operaBrassRule)
            .frame(width: 1.5, height: ropeH)
            .shadow(color: .black.opacity(isDarkBackdrop ? 0.40 : 0.18), radius: 2, y: 1)
          Circle()
            .fill(theme.palette.operaBrassRule)
            .frame(width: 4.5, height: 4.5)
        }
        .offset(x: studInset, y: -(ropeH + 2))
      }
      .overlay(alignment: .topTrailing) {
        VStack(spacing: 0) {
          Rectangle()
            .fill(theme.palette.operaBrassRule)
            .frame(width: 1.5, height: ropeH)
            .shadow(color: .black.opacity(isDarkBackdrop ? 0.40 : 0.18), radius: 2, y: 1)
          Circle()
            .fill(theme.palette.operaBrassRule)
            .frame(width: 4.5, height: 4.5)
        }
        .offset(x: -studInset, y: -(ropeH + 2))
      }
      // Plane-6 foreground separation onto the valance/curtains behind
      .shadow(color: .black.opacity(isDarkBackdrop ? 0.44 : 0.22), radius: 2, y: 1.5)
      .shadow(color: .black.opacity(isDarkBackdrop ? 0.52 : 0.20), radius: 9, y: 5)
      .padding(.top, ropeH)
      .fixedSize(horizontal: false, vertical: true)
  }

  private var usesLightBannerInk: Bool {
    if let rgb = clampedCurtainRGB {
      return TintGamut.curtainUsesLightInk(for: rgb)
    }
    switch resolvedStyleId {
    case StageCatalog.expandingCurtainSignId:
      return isDarkBackdrop ? true : !theme.isDarkChrome
    case StageCatalog.marqueeBannerSignId:
      return !theme.isDarkChrome
    default:
      return theme.isDarkChrome
    }
  }

  // Style 2 (Pass Lv 4): Expanding pleated proscenium curtain valance with gold bullion fringe
  private var expandingCurtainBanner: some View {
    let lightInk = usesLightBannerInk
    // Pleats only shift luminance AWAY from text ink so contrast stays >= 7.0:1 WCAG AAA
    // even at the lightest dark-velvet or darkest light-drape gamut boundaries.
    let pleatTint: Color = lightInk ? Color.black : Color.white
    let strongPleatOpacity: Double = lightInk ? 0.10 : 0.18
    let softPleatOpacity: Double = lightInk ? 0.04 : 0.07

    let finialSize: CGFloat = compact ? 6 : 7

    return
      bannerTextStack
      .padding(.horizontal, compact ? 18 : 24)
      .padding(.vertical, compact ? 6 : 8)
      .background {
        ZStack {
          UnevenRoundedRectangle(
            topLeadingRadius: 2,
            bottomLeadingRadius: compact ? 10 : 12,
            bottomTrailingRadius: compact ? 10 : 12,
            topTrailingRadius: 2
          )
          .fill(bannerFill)

          // Polarity-matched vertical fabric pleats strictly preserving >= 7.0:1 WCAG AAA contrast
          Canvas { ctx, size in
            let pleatCount = 9
            let step = size.width / CGFloat(pleatCount)
            for idx in 0..<pleatCount {
              let rect = CGRect(
                x: CGFloat(idx) * step, y: 0, width: step * 0.45, height: size.height)
              ctx.fill(
                Path(rect),
                with: .color(
                  pleatTint.opacity(idx.isMultiple(of: 2) ? strongPleatOpacity : softPleatOpacity)
                )
              )
            }
          }
          .clipShape(
            UnevenRoundedRectangle(
              topLeadingRadius: 2,
              bottomLeadingRadius: compact ? 10 : 12,
              bottomTrailingRadius: compact ? 10 : 12,
              topTrailingRadius: 2
            )
          )
        }
      }
      .overlay(alignment: .bottom) {
        // Gold bullion fringe hem along lower curve
        HStack(spacing: 4) {
          ForEach(0..<(compact ? 11 : 15), id: \.self) { _ in
            Capsule()
              .fill(theme.palette.operaBrassRule)
              .frame(width: 2.5, height: compact ? 4 : 5)
          }
        }
        .offset(y: compact ? 2 : 2.5)
      }
      .overlay {
        UnevenRoundedRectangle(
          topLeadingRadius: 2,
          bottomLeadingRadius: compact ? 10 : 12,
          bottomTrailingRadius: compact ? 10 : 12,
          topTrailingRadius: 2
        )
        .stroke(bannerRule, lineWidth: 1.2)
      }
      .overlay(alignment: .top) {
        // Brass curtain rod with end finials sized strictly to the valance width
        HStack(spacing: 0) {
          Circle()
            .fill(theme.palette.operaBrassRule)
            .frame(width: finialSize, height: finialSize)
          Rectangle()
            .fill(theme.palette.operaBrassRule)
            .frame(height: 2.5)
          Circle()
            .fill(theme.palette.operaBrassRule)
            .frame(width: finialSize, height: finialSize)
        }
        .padding(.horizontal, -4)
        .offset(y: -(finialSize * 0.5))
      }
      // Plane-6 foreground separation onto the valance/curtains behind
      .shadow(color: .black.opacity(isDarkBackdrop ? 0.44 : 0.24), radius: 2, y: 1.5)
      .shadow(color: .black.opacity(isDarkBackdrop ? 0.52 : 0.22), radius: 9, y: 5)
      .padding(.top, finialSize * 0.5)
      .fixedSize(horizontal: false, vertical: true)
  }

  // Style 3 (Pass Lv 7): Swallowtail broadsheet marquee ribbon with Art Deco brass studs
  private var marqueeRibbonBanner: some View {
    bannerTextStack
      .padding(.horizontal, compact ? 22 : 28)
      .padding(.vertical, compact ? 6 : 8)
      .background(bannerFill, in: StageSwallowtailRibbonShape(tailDepth: compact ? 10 : 13))
      .overlay {
        StageSwallowtailRibbonShape(tailDepth: compact ? 10 : 13)
          .stroke(bannerRule, lineWidth: 1.5)
      }
      .overlay(alignment: .leading) {
        Circle()
          .fill(theme.palette.operaBrassRule)
          .frame(width: 4, height: 4)
          .padding(.leading, compact ? 13 : 16)
      }
      .overlay(alignment: .trailing) {
        Circle()
          .fill(theme.palette.operaBrassRule)
          .frame(width: 4, height: 4)
          .padding(.trailing, compact ? 13 : 16)
      }
      // Plane-6 foreground separation onto the valance/curtains behind
      .shadow(color: .black.opacity(isDarkBackdrop ? 0.46 : 0.24), radius: 2, y: 1.5)
      .shadow(color: .black.opacity(isDarkBackdrop ? 0.54 : 0.22), radius: 9, y: 5)
      .fixedSize(horizontal: false, vertical: true)
  }

  private var bannerTextStack: some View {
    VStack(spacing: 1) {
      Text(title)
        .font(
          compact
            ? theme.typography.jewelBadge
            : .system(.caption, design: .serif, weight: .bold)
        )
        .tracking(0.8)
        .foregroundStyle(bannerInk)
        .lineLimit(1)
        .minimumScaleFactor(0.76)

      if let subtitle {
        Text(subtitle)
          .font(theme.typography.jewelBadge)
          .foregroundStyle(bannerInk)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
      }
    }
  }
}

/// Vaudeville notched-corner placard shape for `StageSignBannerView` (`hanging_sign`).
private nonisolated struct StageNotchedPlacardShape: Shape {
  let notch: CGFloat

  func path(in rect: CGRect) -> Path {
    let n = min(notch, min(rect.width, rect.height) * 0.28)
    var p = Path()
    p.move(to: CGPoint(x: rect.minX + n, y: rect.minY))
    p.addLine(to: CGPoint(x: rect.maxX - n, y: rect.minY))
    p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + n))
    p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - n))
    p.addLine(to: CGPoint(x: rect.maxX - n, y: rect.maxY))
    p.addLine(to: CGPoint(x: rect.minX + n, y: rect.maxY))
    p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - n))
    p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + n))
    p.closeSubpath()
    return p
  }
}

/// Broadsheet swallowtail pennant ribbon shape for `StageSignBannerView` (`marquee_banner`).
private nonisolated struct StageSwallowtailRibbonShape: Shape {
  let tailDepth: CGFloat

  func path(in rect: CGRect) -> Path {
    let d = min(tailDepth, rect.width * 0.16)
    var p = Path()
    p.move(to: CGPoint(x: rect.minX, y: rect.minY))
    p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
    p.addLine(to: CGPoint(x: rect.maxX - d, y: rect.midY))
    p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
    p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
    p.addLine(to: CGPoint(x: rect.minX + d, y: rect.midY))
    p.closeSubpath()
    return p
  }
}

/// Additive 1920s broadsheet cutout flourish styles for `RevealSurrealOverlay`.
public nonisolated enum StageRevealHighlight: Equatable, Hashable, Sendable {
  case standard
  /// RuleSet v6 Authentic Mirror (+1%) emerald-and-brass cutout ribbon + mirror glint sparkles.
  case authenticMirror
  /// RuleSet v6 100% Poll Sweep "EXTRA!" broadsheet headline crest + wide ticker-tape confetti.
  case pollSweep
}

/// Surreal 1920s comic-starburst point callout + orbiting dizzy stars & confetti motes on Reveal!
public struct RevealSurrealOverlay: View {
  public let winner: RelativeWinner
  public let deltaText: String
  public let avatarHeight: CGFloat
  public let isDarkBackdrop: Bool
  public let highlight: StageRevealHighlight

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var appeared: Bool = false

  public init(
    winner: RelativeWinner,
    deltaText: String,
    avatarHeight: CGFloat = 380,
    isDarkBackdrop: Bool = false,
    highlight: StageRevealHighlight = .standard
  ) {
    self.winner = winner
    self.deltaText = deltaText
    self.avatarHeight = avatarHeight
    self.isDarkBackdrop = isDarkBackdrop
    self.highlight = highlight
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
          Text("0")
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
          let confettiCount = highlight == .pollSweep ? 14 : 8

          ForEach(0..<confettiCount, id: \.self) { idx in
            let spread = highlight == .pollSweep ? (w * 0.34) : (w * 0.14)
            let originX = highlight == .pollSweep ? (w * 0.5) : burstX
            let angle = Double(idx) * (highlight == .pollSweep ? 0.45 : 0.78)
            let dx = CGFloat(cos(angle)) * spread
            let dy = CGFloat(sin(angle)) * (highlight == .pollSweep ? 38 : 26)
            RoundedRectangle(cornerRadius: 2)
              .fill(confettiColor(idx))
              .frame(width: idx.isMultiple(of: 2) ? 10 : 7, height: 5)
              .rotationEffect(.degrees(Double(idx * 37) + (appeared ? 18 : 0)))
              .position(x: originX + dx, y: max(minBurstY - 24, burstY - 26 + dy))
              .opacity(appeared ? 0.94 : 0)
          }

          if highlight != .standard {
            highlightRibbonBanner(
              title: highlight == .pollSweep ? "EXTRA! 100% SWEEP" : "AUTHENTIC MIRROR +1%",
              isSweep: highlight == .pollSweep
            )
            .position(x: w * 0.5, y: max(74, minBurstY - 32))
            .scaleEffect(appeared ? 1.0 : 0.78)
            .opacity(appeared ? 1.0 : 0)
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

  private func highlightRibbonBanner(title: String, isSweep: Bool) -> some View {
    let ribbonShape = StageNotchedPlacardShape(notch: 6)
    let fillColor = isSweep ? theme.palette.youGoldSurface : theme.palette.vellumElevated
    let borderColor = isSweep ? theme.palette.loseCrimson : theme.palette.winEmerald
    let textColor = isSweep ? theme.palette.loseCrimson : theme.palette.winEmerald

    return HStack(spacing: 6) {
      Image(systemName: isSweep ? "star.fill" : "sparkles")
        .font(theme.typography.jewelBadge)
      Text(title)
        .font(theme.typography.jewelBadge)
        .tracking(1.1)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
      Image(systemName: isSweep ? "star.fill" : "sparkles")
        .font(theme.typography.jewelBadge)
    }
    .foregroundStyle(textColor)
    .padding(.horizontal, 14)
    .padding(.vertical, 6)
    .background {
      ZStack {
        ribbonShape
          .fill(theme.palette.vellumSheet)
          .padding(-2)
        ribbonShape
          .fill(fillColor)
        ribbonShape
          .stroke(borderColor, lineWidth: 1.8)
      }
      .shadow(color: Color.black.opacity(isDarkBackdrop ? 0.42 : 0.16), radius: 5, y: 2)
    }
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
  public let lightingId: String?

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    height: CGFloat = 46,
    horizontalInset: CGFloat = 0,
    stageThemeId: String = StageCatalog.standardBroadsheetId,
    isFootlightsEnabled: Bool = false,
    lightingId: String? = nil
  ) {
    self.height = height
    self.horizontalInset = horizontalInset
    self.stageThemeId = stageThemeId
    self.isFootlightsEnabled = isFootlightsEnabled
    self.lightingId = lightingId
  }

  public var body: some View {
    let isDarkTheme =
      stageThemeId == StageCatalog.midnightGrandOperaId
      || stageThemeId == StageCatalog.parlorEmeraldId
    let isGaslight = lightingId == StageCatalog.emeraldGaslightId
    let isFootlights = isFootlightsEnabled || lightingId == StageCatalog.gildedFootlightsId

    ZStack(alignment: .bottom) {
      // Warm theatrical footlight, speakeasy gaslight, or dark-stage rim-blending up-glow
      // anchored to the floorboards so Option A 2px paper rims catch warm stage bounce light.
      if isFootlights || isGaslight || isDarkTheme {
        let midColor: Color =
          if isGaslight {
            theme.palette.gaslightBeamEmerald
          } else if isFootlights {
            theme.palette.footlightGlowMid
          } else {
            theme.palette.operaDaylightAmbient
          }
        let baseColor: Color =
          if isGaslight {
            theme.palette.gaslightMoteChampagne
          } else if isFootlights {
            theme.palette.footlightGlowBase
          } else {
            theme.palette.footlightGlowMid
          }
        let midOpacity: Double =
          (isFootlights || isGaslight) ? (isDarkTheme ? 0.26 : 0.15) : 0.11
        let baseOpacity: Double =
          (isFootlights || isGaslight) ? (isDarkTheme ? 0.38 : 0.23) : 0.18
        LinearGradient(
          colors: [
            Color.clear,
            midColor.opacity(midOpacity),
            baseColor.opacity(baseOpacity),
          ],
          startPoint: .top,
          endPoint: .bottom
        )
        .frame(maxWidth: .infinity)
        .frame(height: height + (isDarkTheme ? 128 : 96))
        .padding(.horizontal, horizontalInset)
      }

      Group {
        if let floorImage = StageArtAsset.image(for: StageArtAsset.floor(for: stageThemeId)) {
          ZStack(alignment: .top) {
            Image(uiImage: floorImage)
              .resizable()
              .frame(maxWidth: .infinity)
              .frame(height: height)

            // Plane-2/4 grounded wing contact shadows along outer apron edges behind the avatars
            // plus crisp horizon bevel depth where flanking proscenium curtains meet the floorboards.
            LinearGradient(
              colors: [
                Color.black.opacity(isDarkTheme ? 0.34 : 0.14),
                Color.clear,
              ],
              startPoint: .top,
              endPoint: .bottom
            )
            .frame(height: min(14, height * 0.28))

            HStack(spacing: 0) {
              LinearGradient(
                stops: [
                  .init(color: Color.black.opacity(isDarkTheme ? 0.42 : 0.18), location: 0.0),
                  .init(color: Color.black.opacity(isDarkTheme ? 0.18 : 0.07), location: 0.55),
                  .init(color: Color.clear, location: 1.0),
                ],
                startPoint: .leading,
                endPoint: .trailing
              )
              .frame(maxWidth: 136)
              Spacer(minLength: 0)
              LinearGradient(
                stops: [
                  .init(color: Color.clear, location: 0.0),
                  .init(color: Color.black.opacity(isDarkTheme ? 0.18 : 0.07), location: 0.45),
                  .init(color: Color.black.opacity(isDarkTheme ? 0.42 : 0.18), location: 1.0),
                ],
                startPoint: .leading,
                endPoint: .trailing
              )
              .frame(maxWidth: 136)
            }
            .frame(height: height)

            Rectangle()
              .fill(
                isDarkTheme
                  ? theme.palette.operaBrassRule.opacity(0.65)
                  : theme.palette.stageBoardsLine.opacity(0.70)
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

/// Compact inline Front-Page Gazette notice banner for persistence or gameplay errors across any screen.
public struct SurrealErrorBanner: View {
  public let message: String
  public let onDismiss: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme

  public init(message: String, onDismiss: @escaping () -> Void) {
    self.message = message
    self.onDismiss = onDismiss
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: theme.metrics.gazetteCornerRadius)
    HStack(spacing: 8) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.caption.weight(.bold))
        .foregroundStyle(theme.palette.loseCrimson)
        .accessibilityHidden(true)

      Text(message)
        .font(theme.typography.caption)
        .foregroundStyle(theme.palette.inkPrimary)
        .fixedSize(horizontal: false, vertical: true)

      Spacer(minLength: 4)

      Button {
        onDismiss()
      } label: {
        BroadsheetButtonLabel("OK", role: .compact)
      }
      .buttonStyle(BroadsheetPressButtonStyle())
      .accessibilityLabel("Dismiss notice")
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .background(theme.palette.vellumElevated, in: shape)
    .overlay(shape.stroke(theme.palette.loseCrimson.opacity(0.75), lineWidth: 1.25))
    .overlay(
      RoundedRectangle(cornerRadius: 1)
        .stroke(theme.palette.doubleRule.opacity(0.65), lineWidth: 0.6)
        .padding(2.5)
    )
    .shadow(color: .black.opacity(theme.isDarkChrome ? 0.24 : 0.08), radius: 6, y: 2)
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

/// Deterministic podium paper-flutter and ink-puff burst profile for a `StageGagKind`.
public nonisolated struct StagePodiumAccentSpec: Equatable, Hashable, Sendable {
  public let paperFlutterCount: Int
  public let inkPuffCount: Int
  public let hasPodiumReactiveBurst: Bool

  public init(paperFlutterCount: Int, inkPuffCount: Int) {
    self.paperFlutterCount = paperFlutterCount
    self.inkPuffCount = inkPuffCount
    self.hasPodiumReactiveBurst = paperFlutterCount > 0 || inkPuffCount > 0
  }
}

/// High-drama 1920s broadsheet theatrical stage gags triggered during debate moments
/// (Conviction Clash, 100% Poll Sweep, Flip-Flop, Authentic Mirror) or auditioned on the Wardrobe Stage tab.
public nonisolated enum StageGagKind: String, CaseIterable, Equatable, Hashable, Sendable {
  case convictionClash
  case pollSweep
  case flipFlop
  case authenticMirror

  public var shortLabel: String {
    switch self {
    case .convictionClash: "Clash Gavel"
    case .pollSweep: "Extra! Sweep"
    case .flipFlop: "Tomato Splat"
    case .authenticMirror: "Mirror Glint"
    }
  }

  /// Reactive podium paper-flutter & printing-press ink-puff accent counts for this gag.
  public var podiumAccentSpec: StagePodiumAccentSpec {
    switch self {
    case .convictionClash:
      StagePodiumAccentSpec(paperFlutterCount: 6, inkPuffCount: 5)
    case .pollSweep:
      StagePodiumAccentSpec(paperFlutterCount: 8, inkPuffCount: 6)
    case .flipFlop, .authenticMirror:
      StagePodiumAccentSpec(paperFlutterCount: 0, inkPuffCount: 0)
    }
  }

  /// Deterministic normalized play progress in `[0, 1]` for a given elapsed duration (seconds).
  public static func normalizedProgress(
    elapsed: TimeInterval,
    duration: TimeInterval = 1.8,
    reduceMotion: Bool
  ) -> Double {
    if reduceMotion {
      return 0.42
    }
    guard duration > 0 else { return 1.0 }
    return min(max(elapsed / duration, 0.0), 1.0)
  }
}

/// Pure SwiftUI Canvas living debate stage gags (zero `.riv` bloat, zero bundle assets, 30 Hz Canvas,
/// 100% gated by `accessibilityReduceMotion` and halted automatically when idle or off-screen).
public struct StageGagOverlayView: View {
  public let gag: StageGagKind?
  public let triggerCount: Int
  public let isDarkBackdrop: Bool
  public let isActive: Bool
  /// Optional deterministic preview progress (`0...1`) used in static screenshots or Reduce Motion.
  public let frozenProgress: Double?

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.scenePhase) private var scenePhase

  @State private var startedAt: Date?
  @State private var isPlaying: Bool = false

  private let duration: TimeInterval = 1.85

  public init(
    gag: StageGagKind?,
    triggerCount: Int,
    isDarkBackdrop: Bool = false,
    isActive: Bool = true,
    frozenProgress: Double? = nil
  ) {
    self.gag = gag
    self.triggerCount = triggerCount
    self.isDarkBackdrop = isDarkBackdrop
    self.isActive = isActive
    self.frozenProgress = frozenProgress
  }

  public var body: some View {
    Group {
      if let gag {
        if let frozenProgress {
          Canvas { ctx, size in
            drawGag(gag, progress: frozenProgress, in: &ctx, size: size)
          }
        } else if reduceMotion {
          if isPlaying {
            Canvas { ctx, size in
              drawGag(
                gag,
                progress: StageGagKind.normalizedProgress(elapsed: 0, reduceMotion: true),
                in: &ctx,
                size: size
              )
            }
          }
        } else if isPlaying && isActive && scenePhase == .active {
          TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let elapsed = context.date.timeIntervalSince(startedAt ?? context.date)
            let p = StageGagKind.normalizedProgress(
              elapsed: elapsed,
              duration: duration,
              reduceMotion: false
            )
            Canvas { ctx, size in
              if p < 1.0 {
                drawGag(gag, progress: p, in: &ctx, size: size)
              }
            }
          }
        }
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
    .onChange(of: triggerCount) { _, newValue in
      guard newValue > 0, gag != nil else { return }
      startedAt = Date()
      isPlaying = true
      let scheduledCount = newValue
      Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(Int(duration * 1000)))
        if triggerCount == scheduledCount {
          isPlaying = false
        }
      }
    }
    .onAppear {
      if triggerCount > 0 && gag != nil && frozenProgress == nil {
        startedAt = Date()
        isPlaying = true
      }
    }
  }

  private func drawGag(
    _ kind: StageGagKind,
    progress p: Double,
    in ctx: inout GraphicsContext,
    size: CGSize
  ) {
    let fadeOut = p > 0.78 ? max(0.0, (1.0 - p) / 0.22) : 1.0
    ctx.opacity = fadeOut
    switch kind {
    case .convictionClash:
      drawConvictionClashGavel(progress: p, in: &ctx, size: size)
    case .pollSweep:
      drawPollSweepBroadsheets(progress: p, in: &ctx, size: size)
    case .flipFlop:
      drawFlipFlopTomato(progress: p, in: &ctx, size: size)
    case .authenticMirror:
      drawAuthenticMirrorGlint(progress: p, in: &ctx, size: size)
    }
  }

  private func drawConvictionClashGavel(
    progress p: Double,
    in ctx: inout GraphicsContext,
    size: CGSize
  ) {
    let impactX = size.width * 0.74
    let impactY = size.height * 0.68
    let slam = min(1.0, p / 0.22)
    let bounce = p > 0.22 ? sin((p - 0.22) * 24.0) * exp(-(p - 0.22) * 5.2) * 0.18 : 0.0
    let swingAngle = (-0.95 * (1.0 - slam) + bounce)

    if p >= 0.18 {
      let burstT = min(1.0, (p - 0.18) / 0.25)
      let r: CGFloat = 22 + 24 * CGFloat(burstT)

      // Concentric antique brass gavel shock-rings expanding outward on slam
      for ringIdx in 0..<2 {
        let ringT = min(1.0, max(0.0, (p - 0.18 - Double(ringIdx) * 0.06) / 0.36))
        if ringT > 0 {
          let ringR = r * (1.05 + CGFloat(ringT) * (ringIdx == 0 ? 0.55 : 0.92))
          let ringAlpha = max(0.0, 1.0 - ringT) * 0.82
          let ringRect = CGRect(
            x: impactX - ringR, y: impactY - ringR * 0.78, width: ringR * 2, height: ringR * 1.56)
          ctx.stroke(
            Path(ellipseIn: ringRect),
            with: .color(theme.palette.vellumElevated.opacity(ringAlpha)),
            lineWidth: 4.2
          )
          ctx.stroke(
            Path(ellipseIn: ringRect),
            with: .color(theme.palette.brassGoldBright.opacity(ringAlpha)),
            lineWidth: 2.0
          )
        }
      }

      var star = Path()
      let pts = 10
      for i in 0..<(pts * 2) {
        let ang = (Double(i) / Double(pts * 2)) * .pi * 2.0 - .pi / 2.0
        let rad = i.isMultiple(of: 2) ? r : r * 0.48
        let pt = CGPoint(x: impactX + cos(ang) * rad, y: impactY + sin(ang) * rad)
        if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
      }
      star.closeSubpath()
      ctx.fill(star, with: .color(theme.palette.vellumElevated))
      ctx.stroke(star, with: .color(theme.palette.inkPrimary), lineWidth: 2.2)

      var inner = Path()
      for i in 0..<(pts * 2) {
        let ang = (Double(i) / Double(pts * 2)) * .pi * 2.0 - .pi / 2.0
        let rad = (i.isMultiple(of: 2) ? r : r * 0.48) * 0.76
        let pt = CGPoint(x: impactX + cos(ang) * rad, y: impactY + sin(ang) * rad)
        if i == 0 { inner.move(to: pt) } else { inner.addLine(to: pt) }
      }
      inner.closeSubpath()
      ctx.fill(inner, with: .color(theme.palette.youGold.opacity(0.90)))

      // Crisp 1920s copperplate woodcut impact hatch ticks around starburst (rim-aware on dark stages!)
      let hatchColor =
        isDarkBackdrop
        ? theme.palette.vellumElevated.opacity(0.90)
        : theme.palette.inkPrimary.opacity(0.85)
      for hIdx in 0..<8 {
        let a = (Double(hIdx) / 8.0) * .pi * 2.0 + 0.22
        var tick = Path()
        tick.move(to: CGPoint(x: impactX + cos(a) * (r * 0.85), y: impactY + sin(a) * (r * 0.85)))
        tick.addLine(
          to: CGPoint(x: impactX + cos(a) * (r * 1.18), y: impactY + sin(a) * (r * 1.18)))
        ctx.stroke(tick, with: .color(hatchColor), lineWidth: isDarkBackdrop ? 2.0 : 1.5)
      }

      // Reactive podium paper-flutter sheets & dip-pen woodcut ink-puff bursts off both lecterns
      let podiumT = min(1.0, max(0.0, (p - 0.18) / 0.72))
      drawPodiumPaperFlutterAndInkPuffs(
        spec: StageGagKind.convictionClash.podiumAccentSpec,
        progress: podiumT,
        isSweep: false,
        in: &ctx,
        size: size
      )
    }

    ctx.drawLayer { layer in
      layer.translateBy(x: impactX - 42, y: impactY + 6)
      layer.rotate(by: .radians(swingAngle))

      let handleRim = CGRect(x: -6, y: -6.5, width: 56, height: 13)
      layer.fill(
        Path(roundedRect: handleRim, cornerRadius: 4),
        with: .color(theme.palette.vellumElevated)
      )
      let handleRect = CGRect(x: -3, y: -4.2, width: 50, height: 8.4)
      layer.fill(
        Path(roundedRect: handleRect, cornerRadius: 3),
        with: .color(theme.palette.brassGoldDeep)
      )
      layer.stroke(
        Path(roundedRect: handleRect, cornerRadius: 3),
        with: .color(theme.palette.inkPrimary),
        lineWidth: 1.8
      )

      let headRim = CGRect(x: 34, y: -21, width: 25, height: 42)
      layer.fill(
        Path(roundedRect: headRim, cornerRadius: 6),
        with: .color(theme.palette.vellumElevated)
      )
      let headRect = CGRect(x: 37, y: -18, width: 19, height: 36)
      layer.fill(
        Path(roundedRect: headRect, cornerRadius: 4),
        with: .color(theme.palette.hudEspresso)
      )
      layer.stroke(
        Path(roundedRect: headRect, cornerRadius: 4),
        with: .color(theme.palette.inkPrimary),
        lineWidth: 2.0
      )

      let topBand = CGRect(x: 36, y: -14, width: 21, height: 5)
      let botBand = CGRect(x: 36, y: 9, width: 21, height: 5)
      layer.fill(Path(topBand), with: .color(theme.palette.brassGoldBright))
      layer.stroke(Path(topBand), with: .color(theme.palette.inkPrimary), lineWidth: 1.2)
      layer.fill(Path(botBand), with: .color(theme.palette.brassGoldBright))
      layer.stroke(Path(botBand), with: .color(theme.palette.inkPrimary), lineWidth: 1.2)
    }
  }

  private func drawPollSweepBroadsheets(
    progress p: Double,
    in ctx: inout GraphicsContext,
    size: CGSize
  ) {
    // Reactive twin-podium speech-script flutter fountains & printing-press halftone ink puffs
    drawPodiumPaperFlutterAndInkPuffs(
      spec: StageGagKind.pollSweep.podiumAccentSpec,
      progress: p,
      isSweep: true,
      in: &ctx,
      size: size
    )

    for idx in 0..<14 {
      let seed = Double(idx) * 1.73205
      let startX = size.width * (0.14 + (seed.truncatingRemainder(dividingBy: 1.0)) * 0.72)
      let startY = size.height * (0.10 + ((seed * 1.9).truncatingRemainder(dividingBy: 1.0)) * 0.24)
      let driftX =
        sin(p * 6.5 + seed * 4.0) * 26.0 + (idx.isMultiple(of: 2) ? 14.0 : -14.0) * p
      let fallY = p * size.height * (0.48 + Double(idx % 3) * 0.12)
      let x = startX + driftX
      let y = startY + fallY
      let angle = (seed * 2.4) + p * (idx.isMultiple(of: 2) ? 3.2 : -3.4)

      ctx.drawLayer { layer in
        layer.translateBy(x: x, y: y)
        layer.rotate(by: .radians(angle))
        if idx.isMultiple(of: 3) {
          var star = Path()
          let r: CGFloat = 9.5
          for i in 0..<8 {
            let a = (Double(i) / 8.0) * .pi * 2.0
            let rad = i.isMultiple(of: 2) ? r : r * 0.34
            let pt = CGPoint(x: cos(a) * rad, y: sin(a) * rad)
            if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
          }
          star.closeSubpath()
          layer.fill(star, with: .color(theme.palette.brassGoldBright))
          layer.stroke(star, with: .color(theme.palette.inkPrimary), lineWidth: 1.4)
        } else if idx.isMultiple(of: 5) {
          // Curling 1920s election ticker-tape streamer ribbon
          var tape = Path()
          tape.move(to: CGPoint(x: -14, y: -4))
          tape.addCurve(
            to: CGPoint(x: 14, y: 4),
            control1: CGPoint(x: -4, y: -12),
            control2: CGPoint(x: 4, y: 12)
          )
          layer.stroke(tape, with: .color(theme.palette.vellumElevated), lineWidth: 6.2)
          layer.stroke(
            tape,
            with: .color(idx.isMultiple(of: 2) ? theme.palette.youGold : theme.palette.loseCrimson),
            lineWidth: 3.4
          )
          layer.stroke(tape, with: .color(theme.palette.inkPrimary), lineWidth: 1.0)
        } else {
          // Jagged hand-snipped "EXTRA!" front-page clipping with halftone stipple rules
          let rim = CGRect(x: -14.5, y: -10.5, width: 29, height: 21)
          layer.fill(Path(rim), with: .color(theme.palette.vellumElevated))
          layer.stroke(Path(rim), with: .color(theme.palette.inkPrimary), lineWidth: 1.2)
          let card = CGRect(x: -12, y: -8.2, width: 24, height: 16.4)
          layer.fill(Path(card), with: .color(theme.palette.vellumSheet))
          layer.stroke(Path(card), with: .color(theme.palette.inkPrimary), lineWidth: 1.6)
          layer.fill(
            Path(CGRect(x: -9.5, y: -5.8, width: 19, height: 4.2)),
            with: .color(
              idx.isMultiple(of: 2) ? theme.palette.loseCrimson : theme.palette.inkPrimary
            )
          )
          // Crisp miniature masthead highlight bar + halftone newsprint dots
          layer.fill(
            Path(CGRect(x: -7.5, y: -4.4, width: 15, height: 1.4)),
            with: .color(theme.palette.vellumElevated)
          )
          layer.fill(
            Path(CGRect(x: -9.5, y: 0.4, width: 8.5, height: 5.5)),
            with: .color(theme.palette.brassGoldDeep.opacity(0.45))
          )
          layer.stroke(
            Path(CGRect(x: -9.5, y: 0.4, width: 8.5, height: 5.5)),
            with: .color(theme.palette.inkPrimary),
            lineWidth: 0.9
          )
          layer.fill(
            Path(CGRect(x: 1.0, y: 0.8, width: 8.5, height: 1.5)),
            with: .color(theme.palette.inkSecondary)
          )
          layer.fill(
            Path(CGRect(x: 1.0, y: 3.6, width: 7.0, height: 1.4)),
            with: .color(theme.palette.inkMuted)
          )
        }
      }
    }
  }

  private func drawFlipFlopTomato(
    progress p: Double,
    in ctx: inout GraphicsContext,
    size: CGSize
  ) {
    let targetX = size.width * 0.72
    let targetY = size.height * 0.66
    let flyT = min(1.0, p / 0.20)
    let x = size.width * 0.10 + (targetX - size.width * 0.10) * CGFloat(flyT)
    let arcY = -sin(flyT * .pi) * 68.0
    let dripY = p > 0.22 ? CGFloat((p - 0.22) * 18.0) : 0.0
    let y = targetY + CGFloat(arcY) + dripY

    if p < 0.20 {
      let rim = CGRect(x: x - 16, y: y - 14, width: 32, height: 28)
      ctx.fill(Path(ellipseIn: rim), with: .color(theme.palette.vellumElevated))
      let body = CGRect(x: x - 13, y: y - 11, width: 26, height: 22)
      ctx.fill(Path(ellipseIn: body), with: .color(theme.palette.loseCrimson))
      ctx.stroke(Path(ellipseIn: body), with: .color(theme.palette.inkPrimary), lineWidth: 1.8)
      return
    }

    let splatScale = CGFloat(min(1.05, 0.55 + (p - 0.20) * 4.2))
    ctx.drawLayer { layer in
      layer.translateBy(x: targetX, y: targetY + dripY)
      layer.scaleBy(x: splatScale, y: splatScale)

      func splatPath(scale s: CGFloat) -> Path {
        var path = Path()
        let lobes = 9
        for i in 0..<(lobes * 2) {
          let ang = (Double(i) / Double(lobes * 2)) * .pi * 2.0
          let r: CGFloat = (i.isMultiple(of: 2) ? (26.0 + CGFloat((i * 7) % 9)) : 14.0) * s
          let pt = CGPoint(x: cos(ang) * r, y: sin(ang) * r)
          if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        path.closeSubpath()
        return path
      }

      layer.fill(splatPath(scale: 1.12), with: .color(theme.palette.vellumElevated))
      layer.fill(splatPath(scale: 1.0), with: .color(theme.palette.loseCrimson))
      layer.stroke(splatPath(scale: 1.0), with: .color(theme.palette.inkPrimary), lineWidth: 1.8)

      var calyx = Path()
      for i in 0..<10 {
        let a = (Double(i) / 10.0) * .pi * 2.0 - .pi / 2.0
        let r: CGFloat = i.isMultiple(of: 2) ? 10.0 : 4.2
        let pt = CGPoint(x: cos(a) * r, y: sin(a) * r)
        if i == 0 { calyx.move(to: pt) } else { calyx.addLine(to: pt) }
      }
      calyx.closeSubpath()
      layer.fill(calyx, with: .color(theme.palette.winEmerald))
      layer.stroke(calyx, with: .color(theme.palette.inkPrimary), lineWidth: 1.4)

      for pip in [CGPoint(x: -11, y: 6), CGPoint(x: 9, y: -9), CGPoint(x: 11, y: 9)] {
        layer.fill(
          Path(ellipseIn: CGRect(x: pip.x - 2.2, y: pip.y - 1.4, width: 4.4, height: 2.8)),
          with: .color(theme.palette.vellumElevated)
        )
      }

      // Copperplate crosshatch shading strokes on lower-right tomato lobe
      for hi in 0..<3 {
        var hatch = Path()
        let off = CGFloat(hi) * 3.8
        hatch.move(to: CGPoint(x: 4 + off, y: 12))
        hatch.addLine(to: CGPoint(x: 10 + off, y: 18))
        layer.stroke(hatch, with: .color(theme.palette.inkPrimary.opacity(0.55)), lineWidth: 1.1)
      }
    }

    // Flying torn "SCANDAL!" / "FLIP!" newsprint cutout slips bursting alongside the tomato splat
    let slipT = min(1.0, max(0.0, (p - 0.20) / 0.55))
    let slipOffsets: [(CGFloat, CGFloat, Double, Bool)] = [
      (-52, -38, -0.34, true),
      (46, -42, 0.28, false),
      (-48, 34, 0.22, false),
      (44, 32, -0.26, true),
    ]
    for (dx, dy, baseRot, isCrimson) in slipOffsets {
      let sx = targetX + dx * CGFloat(0.45 + 0.65 * slipT)
      let sy = targetY + dy * CGFloat(0.45 + 0.65 * slipT) + dripY * 0.6
      ctx.drawLayer { slipLayer in
        slipLayer.translateBy(x: sx, y: sy)
        slipLayer.rotate(by: .radians(baseRot + slipT * (isCrimson ? -0.35 : 0.35)))
        let rim = CGRect(x: -16, y: -9.5, width: 32, height: 19)
        slipLayer.fill(Path(rim), with: .color(theme.palette.vellumElevated))
        slipLayer.stroke(Path(rim), with: .color(theme.palette.inkPrimary), lineWidth: 1.3)
        let body = CGRect(x: -13.5, y: -7.2, width: 27, height: 14.4)
        slipLayer.fill(Path(body), with: .color(theme.palette.vellumSheet))
        slipLayer.stroke(Path(body), with: .color(theme.palette.inkPrimary), lineWidth: 1.4)
        slipLayer.fill(
          Path(CGRect(x: -11, y: -5.0, width: 22, height: 4.5)),
          with: .color(isCrimson ? theme.palette.loseCrimson : theme.palette.inkPrimary)
        )
        slipLayer.fill(
          Path(CGRect(x: -8.5, y: -3.5, width: 17, height: 1.5)),
          with: .color(theme.palette.vellumElevated)
        )
        slipLayer.fill(
          Path(CGRect(x: -10.5, y: 1.5, width: 16, height: 1.6)),
          with: .color(theme.palette.inkSecondary)
        )
        slipLayer.fill(
          Path(CGRect(x: -10.5, y: 4.2, width: 12, height: 1.4)),
          with: .color(theme.palette.inkMuted)
        )
      }
    }
  }

  /// Draws tactile 1920s broadsheet podium paper-flutter speech sheets and woodcut ink-puff clouds
  /// erupting off the left & right debate lecterns on Conviction Clash and Poll Sweep Win.
  private func drawPodiumPaperFlutterAndInkPuffs(
    spec: StagePodiumAccentSpec,
    progress p: Double,
    isSweep: Bool,
    in ctx: inout GraphicsContext,
    size: CGSize
  ) {
    guard spec.hasPodiumReactiveBurst, p > 0 else { return }

    // 1. Crosshatched Option A printing-press ink-puff clouds & dip-pen splatter drops
    for idx in 0..<spec.inkPuffCount {
      let isLeft = idx.isMultiple(of: 2)
      let baseX = size.width * (isLeft ? 0.20 : 0.78)
      let baseY = size.height * (isSweep ? 0.82 : 0.76)
      let spread = CGFloat(idx - spec.inkPuffCount / 2) * 14.0
      let rise = CGFloat(p) * (isSweep ? 62.0 : 48.0) + CGFloat(idx % 3) * 10.0
      let driftX = spread * CGFloat(0.45 + 0.85 * p)
      let cx = baseX + driftX
      let cy = baseY - rise
      let puffScale = CGFloat(0.45 + 0.72 * sin(min(1.0, p) * .pi * 0.78))
      let puffAlpha = max(0.0, 1.0 - max(0.0, (p - 0.58) / 0.42)) * 0.90

      ctx.drawLayer { layer in
        layer.opacity = puffAlpha
        layer.translateBy(x: cx, y: cy)
        layer.scaleBy(x: puffScale, y: puffScale)

        let mainRim = CGRect(x: -16, y: -11, width: 32, height: 22)
        let sideRim = CGRect(x: 4, y: -15, width: 20, height: 18)
        layer.fill(Path(ellipseIn: mainRim), with: .color(theme.palette.vellumElevated))
        layer.fill(Path(ellipseIn: sideRim), with: .color(theme.palette.vellumElevated))

        let cloudFill =
          isDarkBackdrop
          ? theme.palette.hudEspresso.opacity(0.92)
          : theme.palette.inkPrimary.opacity(0.84)
        let mainBody = CGRect(x: -13, y: -8.5, width: 26, height: 17)
        let sideBody = CGRect(x: 6.5, y: -12, width: 15, height: 13.5)
        layer.fill(Path(ellipseIn: mainBody), with: .color(cloudFill))
        layer.fill(Path(ellipseIn: sideBody), with: .color(cloudFill))

        // Copperplate woodcut highlight hatch lines + brass press spark inside the ink cloud
        var hatch = Path()
        hatch.move(to: CGPoint(x: -7, y: 2))
        hatch.addLine(to: CGPoint(x: 5, y: -4))
        hatch.move(to: CGPoint(x: -4, y: 5))
        hatch.addLine(to: CGPoint(x: 8, y: -1))
        layer.stroke(
          hatch,
          with: .color(
            isSweep
              ? theme.palette.brassGoldBright.opacity(0.90)
              : theme.palette.vellumElevated.opacity(0.75)
          ),
          lineWidth: 1.3
        )

        // Two tiny dip-pen ink splatter droplets flicking off the puff edge
        for drop in [CGPoint(x: -18, y: -11), CGPoint(x: 20, y: -6)] {
          layer.fill(
            Path(ellipseIn: CGRect(x: drop.x - 2.6, y: drop.y - 2.6, width: 5.2, height: 5.2)),
            with: .color(theme.palette.vellumElevated)
          )
          layer.fill(
            Path(ellipseIn: CGRect(x: drop.x - 1.7, y: drop.y - 1.7, width: 3.4, height: 3.4)),
            with: .color(isSweep ? theme.palette.brassGoldBright : theme.palette.inkPrimary)
          )
        }
      }
    }

    // 2. Reactive podium paper-flutter speech sheets launching off both lecterns!
    for idx in 0..<spec.paperFlutterCount {
      let isLeft = idx.isMultiple(of: 2)
      let lane = idx / 2
      let anchorX = size.width * (isLeft ? 0.21 : 0.79)
      let anchorY = size.height * 0.80
      let dir: CGFloat = isLeft ? -1.0 : 1.0
      let arcH: CGFloat = (isSweep ? 104.0 : 76.0) + CGFloat(lane) * 14.0
      let launchX =
        dir * CGFloat(18 + lane * 14) * CGFloat(p)
        + CGFloat(sin(p * 9.0 + Double(idx) * 1.35)) * 13.0
      let launchY = -CGFloat(sin(min(1.0, p) * .pi * 0.82)) * arcH + CGFloat(p * p) * 26.0
      let flutterRot =
        Double(dir) * (0.28 + Double(lane) * 0.14)
        + sin(p * 11.5 + Double(idx) * 1.7) * 0.36
      let curlScaleY = CGFloat(0.76 + 0.24 * abs(cos(p * 8.5 + Double(idx))))

      ctx.drawLayer { layer in
        layer.translateBy(x: anchorX + launchX, y: anchorY + launchY)
        layer.rotate(by: .radians(flutterRot))
        layer.scaleBy(x: 1.0, y: curlScaleY)

        // Dog-eared 1920s podium speech note with Option A 2px paper rim
        var rim = Path()
        rim.move(to: CGPoint(x: -11, y: -13))
        rim.addLine(to: CGPoint(x: 6, y: -13))
        rim.addLine(to: CGPoint(x: 11, y: -8))
        rim.addLine(to: CGPoint(x: 11, y: 13))
        rim.addLine(to: CGPoint(x: -11, y: 13))
        rim.closeSubpath()
        layer.fill(rim, with: .color(theme.palette.vellumElevated))
        layer.stroke(rim, with: .color(theme.palette.inkPrimary), lineWidth: 1.4)

        var page = Path()
        page.move(to: CGPoint(x: -8.8, y: -10.8))
        page.addLine(to: CGPoint(x: 4.8, y: -10.8))
        page.addLine(to: CGPoint(x: 8.8, y: -6.8))
        page.addLine(to: CGPoint(x: 8.8, y: 10.8))
        page.addLine(to: CGPoint(x: -8.8, y: 10.8))
        page.closeSubpath()
        layer.fill(page, with: .color(theme.palette.vellumSheet))
        layer.stroke(page, with: .color(theme.palette.inkPrimary), lineWidth: 1.2)

        // Crisp ruled ink speech lines + crimson emphasis bar
        layer.fill(
          Path(CGRect(x: -6.2, y: -7.2, width: 9.5, height: 2.2)),
          with: .color(isSweep ? theme.palette.youGoldDeep : theme.palette.loseCrimson)
        )
        for lineIdx in 0..<3 {
          let ly = -2.2 + CGFloat(lineIdx) * 3.8
          layer.fill(
            Path(CGRect(x: -6.2, y: ly, width: lineIdx == 2 ? 8.2 : 12.2, height: 1.3)),
            with: .color(theme.palette.inkSecondary)
          )
        }
      }
    }
  }

  private func drawAuthenticMirrorGlint(
    progress p: Double,
    in ctx: inout GraphicsContext,
    size: CGSize
  ) {
    let cx = size.width * 0.50
    let cy = size.height * 0.48
    let baseR = min(size.width, size.height) * 0.34
    let glintColor =
      isDarkBackdrop ? theme.palette.footlightMoteGold : theme.palette.brassGoldBright

    // Copperplate sunburst rays radiating softly around the authentic mirror halo
    for rayIdx in 0..<12 {
      let a = (Double(rayIdx) / 12.0) * .pi * 2.0 + p * 0.35
      var ray = Path()
      ray.move(to: CGPoint(x: cx + cos(a) * (baseR * 0.58), y: cy + sin(a) * (baseR * 0.45)))
      ray.addLine(to: CGPoint(x: cx + cos(a) * (baseR * 0.94), y: cy + sin(a) * (baseR * 0.74)))
      ctx.stroke(
        ray,
        with: .color(glintColor.opacity(isDarkBackdrop ? 0.62 : 0.44)),
        lineWidth: isDarkBackdrop ? 2.0 : 1.6
      )
    }

    for idx in 0..<8 {
      let ang = (Double(idx) / 8.0) * .pi * 2.0 + p * 0.85
      let r = baseR * CGFloat(0.84 + 0.22 * sin(p * 5.0 + Double(idx)))
      let x = cx + cos(ang) * r
      let y = cy + sin(ang) * r * 0.78
      let pulse = CGFloat(0.55 + 0.55 * abs(sin(p * 7.2 + Double(idx) * 0.9)))
      let sr: CGFloat = (idx.isMultiple(of: 2) ? 13.0 : 8.5) * pulse

      var star = Path()
      for i in 0..<8 {
        let a = (Double(i) / 8.0) * .pi * 2.0
        let rad = i.isMultiple(of: 2) ? sr : sr * 0.30
        let pt = CGPoint(x: x + cos(a) * rad, y: y + sin(a) * rad)
        if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
      }
      star.closeSubpath()
      ctx.fill(star, with: .color(glintColor))
      ctx.stroke(star, with: .color(theme.palette.inkPrimary), lineWidth: 1.4)
    }
  }
}
