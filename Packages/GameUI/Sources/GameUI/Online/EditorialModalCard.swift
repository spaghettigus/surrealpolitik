import SwiftUI

/// Shared Front-Page Gazette modal card overlay used by all online sheets
/// and confirmation dialogs.
public struct EditorialModalCard<Content: View>: View {
  let maxWidth: CGFloat
  let kicker: String?
  let isBarrierDismissDisabled: Bool
  let onBarrierDismiss: () -> Void
  @ViewBuilder let content: () -> Content

  @Environment(\.surrealpolitikTheme) private var theme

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
        GazetteMastheadStrip(kicker: kicker)
          .padding(.horizontal, 16)
          .padding(.top, 10)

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
