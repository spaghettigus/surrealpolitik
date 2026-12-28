import GameCore
import SwiftUI

/// Unified Light Surreal 1920s Theater stage shell shared across all screens.
/// Quiet vintage paper-moon theater framing bold hand-inked surreal Rive avatars.
public struct TheaterStageBackdrop: View {
  public let route: SurrealpolitikRoute
  public let showBoardFloor: Bool
  public let floorHeight: CGFloat?
  public let dimmed: Bool
  public let spotlightSide: SpotlightSide

  public nonisolated enum SpotlightSide: Equatable, Sendable {
    case balanced
    case leftWinner
    case rightWinner
    case centerSolo
  }

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    route: SurrealpolitikRoute,
    showBoardFloor: Bool = true,
    floorHeight: CGFloat? = nil,
    dimmed: Bool = false,
    spotlightSide: SpotlightSide = .balanced
  ) {
    self.route = route
    self.showBoardFloor = showBoardFloor
    self.floorHeight = floorHeight
    self.dimmed = dimmed
    self.spotlightSide = spotlightSide
  }

  public var body: some View {
    GeometryReader { proxy in
      let w = proxy.size.width
      let h = proxy.size.height
      let curtainW = theme.curtainWidth(for: route, containerWidth: w)

      ZStack(alignment: .top) {
        // 1. Warm sunlit vellum sky backdrop
        LinearGradient(
          colors: [
            theme.palette.stageSunlitTop,
            theme.palette.stageSunlitMid,
            theme.palette.stageSunlitBottom,
          ],
          startPoint: .top,
          endPoint: .bottom
        )

        // 2. Subtle studio sunburst rays & spotlight cones
        Canvas { ctx, size in
          drawSpotlights(in: &ctx, size: size)
        }
        .allowsHitTesting(false)

        // 3. Wooden theater boards at the stage base (aligned cleanly underfoot!)
        if showBoardFloor {
          VStack(spacing: 0) {
            Spacer(minLength: 0)
            stageWoodenFloor(width: w, height: floorHeight ?? max(210, h * 0.28))
          }
        }

        // 4. Hanging 1920s paper moon & twin Art Deco brass theater globes
        let pelmetH: CGFloat = h < 720 ? 78 : 102
        hangingStageProps(width: w, topOffset: pelmetH - 4)

        // 5. Left & right crimson velvet curtains spanning full screen edge-to-edge
        HStack(spacing: 0) {
          velvetCurtain(isLeft: true, width: curtainW, height: h)
          Spacer(minLength: 0)
          velvetCurtain(isLeft: false, width: curtainW, height: h)
        }

        // 6. Top velvet proscenium pelmet with gold trim
        topPelmet(width: w, height: pelmetH)

        if dimmed {
          Color.black.opacity(0.28)
        }
      }
      .frame(width: w, height: h)
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }

  private func drawSpotlights(in ctx: inout GraphicsContext, size: CGSize) {
    let beamColor = theme.palette.spotlightWarm
    switch spotlightSide {
    case .balanced:
      drawCone(
        &ctx, topX: size.width * 0.28, bottomX: size.width * 0.26, size: size, opacity: 0.45,
        color: beamColor)
      drawCone(
        &ctx, topX: size.width * 0.72, bottomX: size.width * 0.74, size: size, opacity: 0.45,
        color: beamColor)
    case .leftWinner:
      drawCone(
        &ctx, topX: size.width * 0.28, bottomX: size.width * 0.28, size: size, opacity: 0.80,
        color: beamColor)
    case .rightWinner:
      drawCone(
        &ctx, topX: size.width * 0.72, bottomX: size.width * 0.72, size: size, opacity: 0.80,
        color: beamColor)
    case .centerSolo:
      drawCone(
        &ctx, topX: size.width * 0.50, bottomX: size.width * 0.50, size: size, opacity: 0.65,
        color: beamColor)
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
    path.move(to: CGPoint(x: topX - 18, y: 112))
    path.addLine(to: CGPoint(x: topX + 18, y: 112))
    path.addLine(to: CGPoint(x: bottomX + size.width * 0.28, y: size.height * 0.86))
    path.addLine(to: CGPoint(x: bottomX - size.width * 0.28, y: size.height * 0.86))
    path.closeSubpath()
    ctx.fill(
      path,
      with: .linearGradient(
        Gradient(colors: [color.opacity(opacity), color.opacity(0.0)]),
        startPoint: CGPoint(x: topX, y: 112),
        endPoint: CGPoint(x: bottomX, y: size.height * 0.86)
      )
    )
  }

  private func hangingStageProps(width: CGFloat, topOffset: CGFloat) -> some View {
    HStack(alignment: .top, spacing: 0) {
      Spacer(minLength: 0)
      sconceLamp
      Spacer(minLength: 0)
      hangingMoon
      Spacer(minLength: 0)
      sconceLamp
      Spacer(minLength: 0)
    }
    .frame(width: min(width * 0.74, 340))
    .padding(.top, topOffset)
  }

  private var sconceLamp: some View {
    VStack(spacing: 0) {
      Rectangle()
        .fill(theme.palette.inkSecondary.opacity(0.55))
        .frame(width: 1.5, height: 14)

      // Art Deco brass pendant cap + glowing milk-glass theater globe
      UnevenRoundedRectangle(
        topLeadingRadius: 8,
        bottomLeadingRadius: 1,
        bottomTrailingRadius: 1,
        topTrailingRadius: 8
      )
      .fill(theme.palette.brassAccent)
      .overlay {
        UnevenRoundedRectangle(
          topLeadingRadius: 8,
          bottomLeadingRadius: 1,
          bottomTrailingRadius: 1,
          topTrailingRadius: 8
        )
        .stroke(theme.palette.inkPrimary.opacity(0.6), lineWidth: 1)
      }
      .frame(width: 18, height: 7)

      Circle()
        .fill(
          RadialGradient(
            colors: [.white, theme.palette.youGoldSurface],
            center: .center,
            startRadius: 1,
            endRadius: 9
          )
        )
        .overlay(Circle().stroke(theme.palette.inkSecondary.opacity(0.75), lineWidth: 1.2))
        .frame(width: 15, height: 15)
        .offset(y: -2)
        .shadow(color: theme.palette.youGold.opacity(0.35), radius: 5, y: 2)
    }
  }

  private var hangingMoon: some View {
    VStack(spacing: 0) {
      Rectangle()
        .fill(theme.palette.inkSecondary.opacity(0.45))
        .frame(width: 1.5, height: 14)
      Image(systemName: "moon.fill")
        .font(.system(size: 26, weight: .regular))
        .foregroundStyle(theme.palette.youGoldSurface)
        .overlay {
          Image(systemName: "moon")
            .font(.system(size: 26, weight: .light))
            .foregroundStyle(theme.palette.inkSecondary)
        }
        .rotationEffect(.degrees(-14))
    }
  }

  private func velvetCurtain(isLeft: Bool, width: CGFloat, height: CGFloat) -> some View {
    ZStack(alignment: isLeft ? .trailing : .leading) {
      LinearGradient(
        colors: isLeft
          ? [theme.palette.curtainShadow, theme.palette.curtainRed, theme.palette.curtainShadow]
          : [theme.palette.curtainShadow, theme.palette.curtainRed, theme.palette.curtainShadow],
        startPoint: .leading,
        endPoint: .trailing
      )
      .frame(width: width, height: height)

      // Crisp inner gold trim & tieback ring
      Rectangle()
        .fill(theme.palette.brassAccent.opacity(0.85))
        .frame(width: 1.8, height: height)

      Circle()
        .fill(theme.palette.youGold)
        .overlay(Circle().stroke(theme.palette.inkPrimary.opacity(0.45), lineWidth: 1))
        .frame(width: 9, height: 9)
        .offset(x: isLeft ? 4 : -4, y: -height * 0.08)
    }
  }

  private func topPelmet(width: CGFloat, height: CGFloat) -> some View {
    VStack(spacing: 0) {
      LinearGradient(
        colors: [theme.palette.curtainShadow, theme.palette.curtainRed],
        startPoint: .top,
        endPoint: .bottom
      )
      .frame(width: width, height: height)
      .overlay(alignment: .bottom) {
        Rectangle()
          .fill(theme.palette.brassAccent)
          .frame(height: 2.5)
      }
    }
  }

  private func stageWoodenFloor(width: CGFloat, height: CGFloat) -> some View {
    ZStack(alignment: .top) {
      LinearGradient(
        colors: [theme.palette.stageBoards, theme.palette.stageSunlitBottom],
        startPoint: .top,
        endPoint: .bottom
      )
      .frame(width: width, height: height)

      Rectangle()
        .fill(theme.palette.stageBoardsLine)
        .frame(height: 1.5)
    }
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
      let minBurstY: CGFloat = h < 520 ? 118 : 136
      let burstY = max(minBurstY, h - avatarHeight * 0.96)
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
          .shadow(color: theme.palette.inkPrimary.opacity(0.35), radius: 1, y: 1)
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

/// Warm wooden theater floor strip anchored directly beneath full-body debaters inside
/// a stage viewport so every candidate's shoes and shadow rest squarely on the boards.
public struct StageFloorBand: View {
  public let height: CGFloat
  public let horizontalInset: CGFloat

  @Environment(\.surrealpolitikTheme) private var theme

  public init(height: CGFloat = 46, horizontalInset: CGFloat = 0) {
    self.height = height
    self.horizontalInset = horizontalInset
  }

  public var body: some View {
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
          .padding(.horizontal, 10)
          .padding(.vertical, 5)
          .background(theme.palette.vellumElevated, in: Capsule())
          .overlay(Capsule().stroke(theme.palette.hairline, lineWidth: 1))
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Dismiss notice")
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .background(theme.palette.loseCrimson.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
    .overlay {
      RoundedRectangle(cornerRadius: 12)
        .stroke(theme.palette.loseCrimson.opacity(0.45), lineWidth: 1)
    }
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
