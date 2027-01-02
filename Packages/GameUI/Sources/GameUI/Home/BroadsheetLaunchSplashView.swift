import SwiftUI

/// Brief 1920s Front-Page Broadsheet Masthead Launch Splash (`THE SURREALPOLITIK`).
/// Displays cleanly on cold launch, auto-turns the page into Home after 1.35s, supports instant
/// tap-to-skip, and collapses smoothly without motion under `accessibilityReduceMotion`.
public struct BroadsheetLaunchSplashView: View {
  public let autoDismissDuration: Duration?
  public let onDismiss: () -> Void

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var didAppear = false

  public init(
    autoDismissDuration: Duration? = .milliseconds(1_350),
    onDismiss: @escaping () -> Void
  ) {
    self.autoDismissDuration = autoDismissDuration
    self.onDismiss = onDismiss
  }

  public var body: some View {
    let isRegular = horizontalSizeClass == .regular

    ZStack {
      theme.palette.vellumSheet
        .ignoresSafeArea()

      if let grain = StageArtAsset.image(for: .cottonPaperGrain) {
        Image(uiImage: grain)
          .resizable(resizingMode: .tile)
          .opacity(theme.isDarkChrome ? 0.08 : max(0.24, theme.palette.paperGrainOpacity))
          .ignoresSafeArea()
          .allowsHitTesting(false)
      }

      // Outer 1920s newsprint front-page border with four corner brass diamonds
      VStack(spacing: 0) {
        // Dateline header
        VStack(spacing: 6) {
          BroadsheetDoubleRule()
          HStack {
            Text("EST. 1924")
            Spacer(minLength: 4)
            Text("SPECIAL EDITION")
            Spacer(minLength: 4)
            Text("ONE BALLOT")
          }
          .font(.system(isRegular ? .footnote : .caption2, design: .serif, weight: .bold))
          .tracking(1.1)
          .foregroundStyle(theme.palette.inkSecondary)
          .lineLimit(1)
          .minimumScaleFactor(0.76)
          BroadsheetDoubleRule()
        }
        .padding(.top, isRegular ? 28 : 16)

        Spacer(minLength: 20)

        // Masthead Nameplate
        VStack(spacing: isRegular ? 14 : 10) {
          if let logoPlate = StageArtAsset.image(for: .appLogoPlate) {
            let plateSide: CGFloat = isRegular ? 192 : 138
            Image(uiImage: logoPlate)
              .resizable()
              .aspectRatio(contentMode: .fill)
              .frame(width: plateSide, height: plateSide)
              .clipShape(RoundedRectangle(cornerRadius: 4))
              .overlay(
                RoundedRectangle(cornerRadius: 4)
                  .stroke(theme.palette.inkPrimary, lineWidth: 1.5)
              )
              .overlay(
                RoundedRectangle(cornerRadius: 3)
                  .stroke(theme.palette.doubleRule, lineWidth: 0.9)
                  .padding(3)
              )
              .shadow(color: Color.black.opacity(0.18), radius: 6, y: 3)
              .padding(.bottom, isRegular ? 6 : 2)
              .accessibilityHidden(true)
              .accessibilityIdentifier("splash.logoPlate")
          }

          Text("THE SPECTACLE")
            .font(.system(isRegular ? .title3 : .subheadline, design: .serif, weight: .bold))
            .tracking(isRegular ? 3.2 : 2.2)
            .foregroundStyle(theme.palette.partyBrass)

          Text("SURREALPOLITIK")
            .font(.system(.largeTitle, design: .serif, weight: .black))
            .tracking(isRegular ? 3.2 : 1.6)
            .foregroundStyle(theme.palette.inkPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.72)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("splash.mastheadTitle")

          HStack(spacing: 10) {
            Rectangle()
              .fill(theme.palette.doubleRule)
              .frame(height: 1.5)
            Text("THE DEBATE EDITION")
              .font(.system(isRegular ? .headline : .footnote, design: .serif, weight: .bold))
              .tracking(2.0)
              .foregroundStyle(theme.palette.inkPrimary)
              .lineLimit(1)
              .fixedSize(horizontal: true, vertical: false)
            Rectangle()
              .fill(theme.palette.doubleRule)
              .frame(height: 1.5)
          }
          .padding(.horizontal, isRegular ? 32 : 8)

          Text("\u{201C}Fighting for truth, honor, and nonsense.\u{201D}")
            .font(.system(isRegular ? .title3 : .subheadline, design: .serif, weight: .medium))
            .italic()
            .foregroundStyle(theme.palette.inkSecondary)
            .multilineTextAlignment(.center)
            .padding(.top, 4)
        }
        .padding(.vertical, isRegular ? 34 : 24)
        .padding(.horizontal, isRegular ? 32 : 16)
        .frame(maxWidth: isRegular ? 640 : .infinity)
        .background(theme.palette.vellumElevated, in: RoundedRectangle(cornerRadius: 2))
        .overlay(
          RoundedRectangle(cornerRadius: 2)
            .stroke(theme.palette.inkPrimary, lineWidth: 2.0)
        )
        .overlay(
          RoundedRectangle(cornerRadius: 1)
            .stroke(theme.palette.doubleRule, lineWidth: 0.9)
            .padding(4.5)
        )
        .overlay(alignment: .topLeading) { cornerDiamond.padding(8) }
        .overlay(alignment: .topTrailing) { cornerDiamond.padding(8) }
        .overlay(alignment: .bottomLeading) { cornerDiamond.padding(8) }
        .overlay(alignment: .bottomTrailing) { cornerDiamond.padding(8) }
        .scaleEffect(reduceMotion || didAppear ? 1.0 : 0.97)
        .opacity(reduceMotion || didAppear ? 1.0 : 0.0)

        Spacer(minLength: 20)

        // Subtle tap-to-turn-page cue
        VStack(spacing: 6) {
          BroadsheetDoubleRule()
          Text("TAP ANYWHERE TO OPEN THE FLOOR")
            .font(.system(isRegular ? .footnote : .caption2, design: .serif, weight: .bold))
            .tracking(1.4)
            .foregroundStyle(theme.palette.inkMuted)
            .lineLimit(1)
            .minimumScaleFactor(0.76)
            .padding(.vertical, 4)
        }
        .padding(.bottom, isRegular ? 24 : 14)
      }
      .padding(.horizontal, isRegular ? 44 : 20)
      .frame(maxWidth: isRegular ? theme.metrics.regularMaxWidth + 60 : .infinity)
    }
    .contentShape(Rectangle())
    .onTapGesture {
      onDismiss()
    }
    .accessibilityElement(children: .contain)
    .accessibilityHint("Tap anywhere to open the debate floor.")
    .accessibilityAction {
      onDismiss()
    }
    .accessibilityIdentifier("splash.mastheadCard")
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
    .onAppear {
      guard !didAppear else { return }
      if reduceMotion {
        didAppear = true
      } else {
        withAnimation(.easeOut(duration: 0.28)) {
          didAppear = true
        }
      }
    }
    .task {
      guard let autoDismissDuration else { return }
      let wait: Duration = reduceMotion ? .milliseconds(650) : autoDismissDuration
      try? await Task.sleep(for: wait)
      guard !Task.isCancelled else { return }
      onDismiss()
    }
  }

  private var cornerDiamond: some View {
    Rectangle()
      .fill(theme.palette.partyBrass)
      .frame(width: 5.5, height: 5.5)
      .rotationEffect(.degrees(45))
      .accessibilityHidden(true)
  }
}
