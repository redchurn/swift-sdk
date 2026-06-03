import SwiftUI

/// Drop-in modal prompt wired to ``RedchurnWinBackController``.
@available(iOS 15.0, *)
public struct WinBackPrompt: View {
    @ObservedObject private var controller: RedchurnWinBackController
    public var onCtaPress: (() async -> Void)?

    public init(
        controller: RedchurnWinBackController,
        onCtaPress: (() async -> Void)? = nil
    ) {
        self.controller = controller
        self.onCtaPress = onCtaPress
    }

    public var body: some View {
        EmptyView()
            .sheet(isPresented: Binding(
                get: { controller.visible },
                set: { newValue in
                    if !newValue {
                        Task { await controller.dismiss() }
                    }
                }
            )) {
                content
                    .presentationDetents([.medium])
            }
    }

    private var content: some View {
        let style = controller.style
        return VStack(alignment: .leading, spacing: 16) {
            Capsule()
                .fill(Color.gray.opacity(0.3))
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)

            Text(controller.title)
                .font(.system(size: style.titleFontSize + 4, weight: fontWeight(style.titleFontWeight)))
                .foregroundColor(RedchurnColor.color(style.textColor))
                .accessibilityAddTraits(.isHeader)

            Text(controller.message)
                .font(.system(size: style.bodyFontSize + 2, weight: fontWeight(style.bodyFontWeight)))
                .foregroundColor(RedchurnColor.color(style.secondaryTextColor))

            Spacer(minLength: 0)

            RedchurnStyledButton(
                title: controller.ctaLabel ?? "Reactivate",
                style: style,
                variant: .primary
            ) {
                Task {
                    if let handler = onCtaPress {
                        await handler()
                    } else {
                        _ = await RedchurnURLOpener.open(controller.ctaUrl)
                    }
                }
            }
            .accessibilityLabel(controller.ctaLabel ?? "Reactivate")

            RedchurnStyledButton(
                title: controller.dismissLabel,
                style: style,
                variant: .secondary
            ) {
                Task { await controller.dismiss() }
            }
            .accessibilityLabel(controller.dismissLabel)
        }
        .padding(20)
        .background(RedchurnColor.color(style.backgroundColor))
    }

    private func fontWeight(_ value: Int) -> Font.Weight {
        switch value {
        case 800: return .heavy
        case 700: return .bold
        case 600: return .semibold
        case 500: return .medium
        default: return .regular
        }
    }
}
