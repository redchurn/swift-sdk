import SwiftUI

public struct RedchurnInAppStyle: Codable, Sendable, Equatable {
    public var accentColor: String
    public var backgroundColor: String
    public var textColor: String
    public var secondaryTextColor: String
    public var sheetBackgroundColor: String
    public var borderRadius: Double
    public var fontFamily: String
    public var customFontFamily: String
    public var titleFontWeight: Int
    public var bodyFontWeight: Int
    public var buttonFontWeight: Int
    public var titleFontSize: Double
    public var bodyFontSize: Double
    public var letterSpacing: Double
    public var buttonStyle: String

    public static let `default` = RedchurnInAppStyle(
        accentColor: "#0a7cff",
        backgroundColor: "#ffffff",
        textColor: "#111111",
        secondaryTextColor: "#666666",
        sheetBackgroundColor: "#ffffff",
        borderRadius: 16,
        fontFamily: "system",
        customFontFamily: "",
        titleFontWeight: 600,
        bodyFontWeight: 400,
        buttonFontWeight: 600,
        titleFontSize: 16,
        bodyFontSize: 13,
        letterSpacing: 0,
        buttonStyle: "filled"
    )
}

enum RedchurnStyleParser {
    static func parse(_ raw: [String: RedchurnJSONValue]?) -> RedchurnInAppStyle {
        guard let raw else { return .default }
        var style = RedchurnInAppStyle.default
        if case .string(let value) = raw["accentColor"] { style.accentColor = value }
        if case .string(let value) = raw["backgroundColor"] { style.backgroundColor = value }
        if case .string(let value) = raw["textColor"] { style.textColor = value }
        if case .string(let value) = raw["secondaryTextColor"] { style.secondaryTextColor = value }
        if case .string(let value) = raw["sheetBackgroundColor"] { style.sheetBackgroundColor = value }
        if case .double(let value) = raw["borderRadius"] { style.borderRadius = max(0, value) }
        if case .int(let value) = raw["borderRadius"] { style.borderRadius = max(0, Double(value)) }
        if case .string(let value) = raw["fontFamily"] { style.fontFamily = value }
        if case .string(let value) = raw["customFontFamily"] { style.customFontFamily = value }
        if case .int(let value) = raw["titleFontWeight"] { style.titleFontWeight = value }
        if case .int(let value) = raw["bodyFontWeight"] { style.bodyFontWeight = value }
        if case .int(let value) = raw["buttonFontWeight"] { style.buttonFontWeight = value }
        if case .double(let value) = raw["titleFontSize"] { style.titleFontSize = max(12, value) }
        if case .int(let value) = raw["titleFontSize"] { style.titleFontSize = max(12, Double(value)) }
        if case .double(let value) = raw["bodyFontSize"] { style.bodyFontSize = max(11, value) }
        if case .int(let value) = raw["bodyFontSize"] { style.bodyFontSize = max(11, Double(value)) }
        if case .double(let value) = raw["letterSpacing"] { style.letterSpacing = value }
        if case .string(let value) = raw["buttonStyle"] { style.buttonStyle = value }
        return style
    }
}

enum RedchurnColor {
    static func color(_ hex: String, fallback: Color = .primary) -> Color {
        let trimmed = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        guard Scanner(string: trimmed).scanHexInt64(&int) else { return fallback }
        let r, g, b, a: Double
        switch trimmed.count {
        case 6:
            r = Double((int >> 16) & 0xff) / 255
            g = Double((int >> 8) & 0xff) / 255
            b = Double(int & 0xff) / 255
            a = 1
        case 8:
            r = Double((int >> 24) & 0xff) / 255
            g = Double((int >> 16) & 0xff) / 255
            b = Double((int >> 8) & 0xff) / 255
            a = Double(int & 0xff) / 255
        default:
            return fallback
        }
        return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

struct RedchurnStyledButton: View {
    let title: String
    let style: RedchurnInAppStyle
    let variant: Variant
    let action: () -> Void

    enum Variant { case primary, secondary }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: max(style.bodyFontSize, 12), weight: fontWeight(style.buttonFontWeight)))
                .foregroundColor(textColor)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 12)
                .background(
                    RoundedRectangle(cornerRadius: style.borderRadius + 8)
                        .fill(backgroundColor)
                        .overlay(
                            RoundedRectangle(cornerRadius: style.borderRadius + 8)
                                .stroke(borderColor, lineWidth: borderWidth)
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private var backgroundColor: Color {
        switch variant {
        case .secondary:
            return .clear
        case .primary:
            switch style.buttonStyle {
            case "outline": return .clear
            case "soft": return RedchurnColor.color(style.accentColor).opacity(0.1)
            default: return RedchurnColor.color(style.accentColor)
            }
        }
    }

    private var borderColor: Color {
        variant == .primary && style.buttonStyle == "outline"
            ? RedchurnColor.color(style.accentColor)
            : .clear
    }

    private var borderWidth: CGFloat {
        variant == .primary && style.buttonStyle == "outline" ? 1.5 : 0
    }

    private var textColor: Color {
        switch variant {
        case .secondary:
            return RedchurnColor.color(style.secondaryTextColor)
        case .primary:
            switch style.buttonStyle {
            case "outline", "soft":
                return RedchurnColor.color(style.accentColor)
            default:
                return .white
            }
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
}
