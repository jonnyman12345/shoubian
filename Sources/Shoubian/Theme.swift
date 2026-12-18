import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255.0,
                  green: Double((hex >> 8) & 0xFF) / 255.0,
                  blue: Double(hex & 0xFF) / 255.0,
                  opacity: alpha)
    }
}

enum Theme {
    static let accent = Color(hex: 0x0071E3)
    static let accentTop = Color(hex: 0x0C80F0)
    static let accentBottom = Color(hex: 0x006EDF)
    static let text = Color(hex: 0x1D1D1F)
    static let sub = Color(hex: 0x6E6E73)
    static let faint = Color(hex: 0x8A8A90)
    static let border = Color(hex: 0xE6E6EA)
    static let hairline = Color(hex: 0xEFEFF2)
    static let canvas = Color(hex: 0xECECEF)
    static let blueSoft = Color(hex: 0xEAF3FF)
    static let green = Color(hex: 0x159957)
    static let greenTop = Color(hex: 0x4CC38A)
    static let fieldBG = Color(hex: 0xF4F4F6)
    static let railBG = Color(hex: 0xFAFAFB)
    static let sidebarTop = Color(hex: 0xF5F5F7)
    static let sidebarBottom = Color(hex: 0xEFEFF2)
    static let rowHover = Color(hex: 0xF4F9FF)
    static let tagBG = Color(hex: 0xF4F4F6)
}

struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 32
    var horizontal: CGFloat = 13
    var fontSize: CGFloat = 12.5
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .medium))
            .foregroundColor(.white.opacity(enabled ? 1 : 0.7))
            .padding(.horizontal, horizontal)
            .frame(height: height)
            .background(
                LinearGradient(colors: [Theme.accentTop, Theme.accentBottom], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .opacity(enabled ? (configuration.isPressed ? 0.82 : 1) : 0.45)
            .contentShape(Rectangle())
    }
}

struct GhostButtonStyle: ButtonStyle {
    var height: CGFloat = 32
    var horizontal: CGFloat = 11
    var fontSize: CGFloat = 12.5
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .medium))
            .foregroundColor(Theme.text.opacity(enabled ? 1 : 0.45))
            .padding(.horizontal, horizontal)
            .frame(height: height)
            .background(Color(hex: 0xF3F3F5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1E1E5), lineWidth: 1))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Rectangle())
    }
}

struct PlainLinkButtonStyle: ButtonStyle {
    var fontSize: CGFloat = 12
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .medium))
            .foregroundColor(Theme.accent.opacity(enabled ? 1 : 0.4))
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

struct IconButton: View {
    let systemName: String
    var size: CGFloat = 15
    var tint: Color = Color(hex: 0x7C7C84)
    var help: String = ""
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size, weight: .regular))
                .foregroundColor(tint)
                .frame(width: 28, height: 28)
                .background(hover ? Color(hex: 0xECECF0) : Color.clear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(help)
    }
}

extension View {
    func card<S: ShapeStyle>(_ fill: S, radius: CGFloat = 12) -> some View {
        self.background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
