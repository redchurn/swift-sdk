import SwiftUI

/// Drop-in banner wired to ``RedchurnBillingRecoveryController``.
@available(iOS 15.0, *)
public struct BillingRecoveryBanner: View {
    @ObservedObject private var controller: RedchurnBillingRecoveryController
    public var onCtaPress: (() async -> Void)?

    public init(
        controller: RedchurnBillingRecoveryController,
        onCtaPress: (() async -> Void)? = nil
    ) {
        self.controller = controller
        self.onCtaPress = onCtaPress
    }

    public var body: some View {
        if controller.visible {
            let style = controller.style
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(controller.title)
                        .font(.system(size: style.titleFontSize - 1, weight: fontWeight(style.titleFontWeight)))
                        .foregroundColor(RedchurnColor.color(style.textColor))
                        .accessibilityAddTraits(.isHeader)
                    Text(controller.message)
                        .font(.system(size: style.bodyFontSize, weight: fontWeight(style.bodyFontWeight)))
                        .foregroundColor(RedchurnColor.color(style.secondaryTextColor))

                    Button {
                        Task {
                            if let handler = onCtaPress {
                                await handler()
                            } else {
                                _ = await RedchurnURLOpener.open(controller.ctaUrl)
                            }
                        }
                    } label: {
                        Text(controller.ctaLabel ?? "Update payment")
                            .font(.system(size: max(style.bodyFontSize, 12), weight: fontWeight(style.buttonFontWeight)))
                            .foregroundColor(buttonTextColor(style))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                    }
                    .background(
                        RoundedRectangle(cornerRadius: max(style.borderRadius - 4, 8))
                            .fill(buttonBackground(style))
                            .overlay(
                                RoundedRectangle(cornerRadius: max(style.borderRadius - 4, 8))
                                    .stroke(buttonBorder(style), lineWidth: style.buttonStyle == "outline" ? 1.5 : 0)
                            )
                    )
                    .padding(.top, 6)
                    .accessibilityLabel(controller.ctaLabel ?? "Update payment")
                }
                Spacer(minLength: 0)

                Button(action: {
                    Task { await controller.dismiss() }
                }) {
                    Image(systemName: "xmark")
                        .font(.footnote.bold())
                        .foregroundColor(RedchurnColor.color(style.textColor))
                        .padding(8)
                        .frame(minWidth: 36, minHeight: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Dismiss")
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: style.borderRadius)
                    .stroke(RedchurnColor.color(style.accentColor).opacity(0.35), lineWidth: 1)
                    .background(
                        RoundedRectangle(cornerRadius: style.borderRadius)
                            .fill(RedchurnColor.color(style.accentColor).opacity(0.08))
                    )
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .accessibilityElement(children: .contain)
        }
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

    private func buttonBackground(_ style: RedchurnInAppStyle) -> Color {
        switch style.buttonStyle {
        case "outline": return .clear
        case "soft": return RedchurnColor.color(style.accentColor).opacity(0.12)
        default: return RedchurnColor.color(style.accentColor)
        }
    }

    private func buttonBorder(_ style: RedchurnInAppStyle) -> Color {
        style.buttonStyle == "outline" ? RedchurnColor.color(style.accentColor) : .clear
    }

    private func buttonTextColor(_ style: RedchurnInAppStyle) -> Color {
        switch style.buttonStyle {
        case "outline", "soft": return RedchurnColor.color(style.accentColor)
        default: return .white
        }
    }
}
