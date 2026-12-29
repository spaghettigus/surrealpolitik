import SwiftUI

/// Shared Fine Cotton Broadsheet double-rule modal card overlay used by all online sheets
/// and confirmation dialogs.
public struct EditorialModalCard<Content: View>: View {
  let maxWidth: CGFloat
  let isBarrierDismissDisabled: Bool
  let onBarrierDismiss: () -> Void
  @ViewBuilder let content: () -> Content

  @Environment(\.surrealpolitikTheme) private var theme

  public init(
    maxWidth: CGFloat = 420,
    isBarrierDismissDisabled: Bool = false,
    onBarrierDismiss: @escaping () -> Void = {},
    @ViewBuilder content: @escaping () -> Content
  ) {
    self.maxWidth = maxWidth
    self.isBarrierDismissDisabled = isBarrierDismissDisabled
    self.onBarrierDismiss = onBarrierDismiss
    self.content = content
  }

  public var body: some View {
    let cardShape = RoundedRectangle(cornerRadius: 20)
    let innerShape = RoundedRectangle(cornerRadius: 17)

    ZStack {
      Color.black.opacity(0.32)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture {
          if !isBarrierDismissDisabled {
            onBarrierDismiss()
          }
        }

      content()
        .frame(maxWidth: maxWidth)
        .background {
          ZStack {
            cardShape
              .fill(theme.palette.vellumElevated)
              .shadow(color: .black.opacity(0.16), radius: 18, y: 8)

            if let grain = BroadsheetArtAsset.image(for: .cottonPaperGrain) {
              Image(uiImage: grain)
                .resizable(resizingMode: .tile)
                .opacity(theme.palette.paperGrainOpacity * 0.65)
                .clipShape(cardShape)
                .allowsHitTesting(false)
            }

            cardShape
              .stroke(theme.palette.inkPrimary.opacity(0.22), lineWidth: 1)

            innerShape
              .stroke(theme.palette.doubleRule.opacity(0.85), lineWidth: 0.75)
              .padding(3.5)
          }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
    }
    .dynamicTypeSize(...DynamicTypeSize.xLarge)
  }
}
