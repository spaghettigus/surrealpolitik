import SwiftUI

/// Shared Front-Page Gazette modal card overlay used by all online sheets
/// and confirmation dialogs.
public struct EditorialModalCard<Content: View>: View {
  let maxWidth: CGFloat?
  let kicker: String?
  let sheetIdentifier: String?
  let isBarrierDismissDisabled: Bool
  let onBarrierDismiss: () -> Void
  @ViewBuilder let content: () -> Content

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    maxWidth: CGFloat? = nil,
    kicker: String? = nil,
    sheetIdentifier: String? = nil,
    isBarrierDismissDisabled: Bool = false,
    onBarrierDismiss: @escaping () -> Void = {},
    @ViewBuilder content: @escaping () -> Content
  ) {
    self.maxWidth = maxWidth
    self.kicker = kicker
    self.sheetIdentifier = sheetIdentifier
    self.isBarrierDismissDisabled = isBarrierDismissDisabled
    self.onBarrierDismiss = onBarrierDismiss
    self.content = content
  }

  public var body: some View {
    let resolvedMaxWidth = maxWidth ?? theme.metrics.modalStandardWidth
    ZStack {
      Color.black.opacity(0.36)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture {
          if !isBarrierDismissDisabled {
            onBarrierDismiss()
          }
        }
        .accessibilityHidden(true)

      VStack(spacing: 0) {
        if let sheetIdentifier {
          GazetteMastheadStrip(kicker: kicker)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .accessibilityIdentifier(sheetIdentifier)
        } else {
          GazetteMastheadStrip(kicker: kicker)
            .padding(.horizontal, 16)
            .padding(.top, 10)
        }

        content()
      }
      .frame(maxWidth: resolvedMaxWidth)
      .background {
        BroadsheetCardBackground()
      }
      .padding(.horizontal, 18)
      .padding(.vertical, 16)
    }
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
  }
}
