import SwiftUI

/// Shared 1920s broadsheet/letterpress modal card overlay used by all online sheets
/// and confirmation dialogs.
public struct EditorialModalCard<Content: View>: View {
  let maxWidth: CGFloat
  let kicker: String?
  let isBarrierDismissDisabled: Bool
  let onBarrierDismiss: () -> Void
  @ViewBuilder let content: () -> Content

  @Environment(\.surrealpolitikTheme) private var theme
  @Environment(\.broadsheetFormStyle) private var formStyle

  public init(
    maxWidth: CGFloat = 420,
    kicker: String? = nil,
    isBarrierDismissDisabled: Bool = false,
    onBarrierDismiss: @escaping () -> Void = {},
    @ViewBuilder content: @escaping () -> Content
  ) {
    self.maxWidth = maxWidth
    self.kicker = kicker
    self.isBarrierDismissDisabled = isBarrierDismissDisabled
    self.onBarrierDismiss = onBarrierDismiss
    self.content = content
  }

  public var body: some View {
    ZStack {
      Color.black.opacity(0.36)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture {
          if !isBarrierDismissDisabled {
            onBarrierDismiss()
          }
        }

      VStack(spacing: 0) {
        if formStyle == .gazette {
          GazetteMastheadStrip()
            .padding(.horizontal, 16)
            .padding(.top, 12)
        }

        if let kicker, !kicker.isEmpty {
          HStack(spacing: 6) {
            Text(kicker.uppercased())
              .font(theme.typography.jewelBadge)
              .tracking(1.0)
              .foregroundStyle(theme.palette.youGoldDeep)
              .lineLimit(1)
              .minimumScaleFactor(0.76)
            Spacer(minLength: 0)
          }
          .padding(.horizontal, 20)
          .padding(.top, formStyle == .gazette ? 8 : 16)
          .padding(.bottom, -6)
        }

        content()
      }
      .frame(maxWidth: maxWidth)
      .background {
        BroadsheetCardBackground()
      }
      .padding(.horizontal, 18)
      .padding(.vertical, 16)
    }
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
  }
}
