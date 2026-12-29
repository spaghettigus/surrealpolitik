import GameCore
import SwiftUI
import UIKit

/// Cached loader for the bundled Fine Cotton Broadsheet stage PNGs in `Bundle.module`.
public enum BroadsheetArtAsset: String, CaseIterable, Sendable {
  case archTop = "broadsheet_arch_top"
  case curtainLeft = "broadsheet_curtain_left"
  case curtainRight = "broadsheet_curtain_right"
  case floorBoards = "broadsheet_floor_boards"
  case cottonPaperGrain = "cotton_paper_grain"

  private static var cache: [BroadsheetArtAsset: UIImage] = [:]

  public static func image(for asset: BroadsheetArtAsset) -> UIImage? {
    if let cached = cache[asset] {
      return cached
    }
    let loaded: UIImage? =
      UIImage(named: asset.rawValue, in: .module, with: nil)
      ?? Bundle.module.url(forResource: asset.rawValue, withExtension: "png")
      .flatMap { UIImage(contentsOfFile: $0.path) }
    if let loaded {
      cache[asset] = loaded
    }
    return loaded
  }
}

/// Unified Fine Cotton Broadsheet 1920s Theater stage shell shared across all screens.
/// White archival cotton paper + monochrome ink-engraved proscenium arch, curtains, and floorboards.
public struct TheaterStageBackdrop: View {
  public let route: SurrealpolitikRoute
  public let showBoardFloor: Bool
  public let floorHeight: CGFloat?
  public let dimmed: Bool
  public let spotlightSide: SpotlightSide
  /// When `false`, the backdrop starts directly beneath an integrated `PlaybillMarqueeHeader`
  /// so the proscenium arch, hanging crescent moon, and curtains sit 100% unobstructed below it.
  public let ignoresTopSafeArea: Bool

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
    ignoresTopSafeArea: Bool = true
  ) {
    self.route = route
    self.showBoardFloor = showBoardFloor
    self.floorHeight = floorHeight
    self.dimmed = dimmed
    self.spotlightSide = spotlightSide
    self.ignoresTopSafeArea = ignoresTopSafeArea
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

      ZStack(alignment: .top) {
        // 1. Pure gallery-white archival cotton paper base gradient
        LinearGradient(
          colors: [
            theme.palette.stageSunlitTop,
            theme.palette.stageSunlitMid,
            theme.palette.stageSunlitBottom,
          ],
          startPoint: .top,
          endPoint: .bottom
        )

        // 2. Seamless archival cotton paper grain tile edge-to-edge under safe area
        if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
          Image(uiImage: grain)
            .resizable(resizingMode: .tile)
            .opacity(theme.palette.paperGrainOpacity)
            .allowsHitTesting(false)
        }

        // 3. Subtle warm paper spotlight wash behind active winner on reveal
        Canvas { ctx, size in
          drawSpotlights(in: &ctx, size: size)
        }
        .allowsHitTesting(false)

        // 4. Engraved perspective oak floorboards at the stage base (when enabled on backdrop)
        if showBoardFloor {
          VStack(spacing: 0) {
            Spacer(minLength: 0)
            StageFloorBand(height: floorHeight ?? max(180, h * 0.24))
          }
        }

        // 5. Full-bleed monochrome ink-engraved linen curtains flanking left & right edges
        HStack(alignment: .top, spacing: 0) {
          broadsheetCurtain(
            asset: .curtainLeft,
            width: curtainW,
            height: curtainHeight,
            fallbackWidth: curtainFallbackW
          )
          Spacer(minLength: 0)
          broadsheetCurtain(
            asset: .curtainRight,
            width: curtainW,
            height: curtainHeight,
            fallbackWidth: curtainFallbackW
          )
        }
        .padding(.top, archHeight * 0.62)
        .allowsHitTesting(false)

        // 6. Full-bleed hand-etched Art Deco proscenium arch with hanging crescent moon & stars
        if let arch = BroadsheetArtAsset.image(for: .archTop) {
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
  private func broadsheetCurtain(
    asset: BroadsheetArtAsset,
    width: CGFloat,
    height: CGFloat,
    fallbackWidth: CGFloat
  ) -> some View {
    if let img = BroadsheetArtAsset.image(for: asset) {
      Image(uiImage: img)
        .resizable()
        .aspectRatio(contentMode: .fill)
        .frame(
          width: width, height: height,
          alignment: asset == .curtainLeft ? .topLeading : .topTrailing
        )
        .clipped()
        .mask {
          LinearGradient(
            stops: asset == .curtainLeft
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
        .overlay(alignment: asset == .curtainLeft ? .trailing : .leading) {
          Rectangle()
            .fill(theme.palette.curtainShadow)
            .frame(width: theme.metrics.hairlineWidth)
        }
    }
  }

  private func drawSpotlights(in ctx: inout GraphicsContext, size: CGSize) {
    switch spotlightSide {
    case .balanced:
      return
    case .leftWinner:
      drawCone(
        &ctx,
        topX: size.width * 0.28,
        bottomX: size.width * 0.28,
        size: size,
        opacity: 0.72,
        color: theme.palette.youGoldSurface
      )
    case .rightWinner:
      drawCone(
        &ctx,
        topX: size.width * 0.72,
        bottomX: size.width * 0.72,
        size: size,
        opacity: 0.72,
        color: theme.palette.oppCobaltSurface
      )
    case .centerSolo:
      drawCone(
        &ctx,
        topX: size.width * 0.50,
        bottomX: size.width * 0.50,
        size: size,
        opacity: 0.45,
        color: theme.palette.spotlightWarm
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
    path.move(to: CGPoint(x: topX - 24, y: 96))
    path.addLine(to: CGPoint(x: topX + 24, y: 96))
    path.addLine(to: CGPoint(x: bottomX + size.width * 0.28, y: size.height * 0.84))
    path.addLine(to: CGPoint(x: bottomX - size.width * 0.28, y: size.height * 0.84))
    path.closeSubpath()
    ctx.fill(
      path,
      with: .linearGradient(
        Gradient(colors: [color.opacity(opacity), color.opacity(0.0)]),
        startPoint: CGPoint(x: topX, y: 96),
        endPoint: CGPoint(x: bottomX, y: size.height * 0.84)
      )
    )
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

          if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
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
        if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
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

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var appeared: Bool = false

  public init(winner: RelativeWinner, deltaText: String, avatarHeight: CGFloat = 380) {
    self.winner = winner
    self.deltaText = deltaText
    self.avatarHeight = avatarHeight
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
          // Deadlock neutral-ink 0.0 medallion centered between the two candidates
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

          // Confetti motes floating cleanly beside & above winner (never colliding with top pill)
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

          // Hand-drawn comic starburst badge (`+2.0` / `+1.0`) with Emerald/Crimson semantic outline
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

          // Orbiting dizzy stars tucked cleanly above the defeated rival's head
          HStack(spacing: 10) {
            Image(systemName: "sparkle")
              .font(.system(size: 13, weight: .bold))
            Image(systemName: "star.fill")
              .font(.system(size: 14, weight: .bold))
            Image(systemName: "sparkle")
              .font(.system(size: 11, weight: .bold))
          }
          .foregroundStyle(theme.palette.youGold)
          .shadow(color: theme.palette.inkPrimary.opacity(0.25), radius: 1, y: 1)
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

/// Engraved perspective light-oak floor strip anchored directly beneath full-body debaters
/// inside a stage viewport so every candidate's shoes and shadow rest squarely on the boards.
public struct StageFloorBand: View {
  public let height: CGFloat
  public let horizontalInset: CGFloat

  @Environment(\.surrealpolitikTheme) private var theme

  public init(height: CGFloat = 46, horizontalInset: CGFloat = 0) {
    self.height = height
    self.horizontalInset = horizontalInset
  }

  public var body: some View {
    Group {
      if let floorImage = BroadsheetArtAsset.image(for: .floorBoards) {
        ZStack(alignment: .top) {
          Image(uiImage: floorImage)
            .resizable()
            .frame(maxWidth: .infinity)
            .frame(height: height)

          Rectangle()
            .fill(theme.palette.stageBoardsLine.opacity(0.6))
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
