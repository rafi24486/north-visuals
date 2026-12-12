import SwiftUI

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

/// North Visuals colour tokens (plum glass theme).
enum NV {
    static let ink = Color(hex: 0xF3ECF5)
    static let soft = Color(hex: 0xE7DCEB)
    static let muted = Color(hex: 0xC9B8CF)
    static let faint = Color(hex: 0xA996B0)
    static let pink = Color(hex: 0xF3C4F7)
    static let lilac = Color(hex: 0xE3A6EE)
    static let orchid = Color(hex: 0xC77DD8)
    static let onAccent = Color(hex: 0x2A1230)
    static let card = Color(hex: 0x28182C, alpha: 0.72)
    static let stroke = Color.white.opacity(0.08)
    static let field = Color.black.opacity(0.28)

    static var accent: LinearGradient {
        LinearGradient(colors: [pink, orchid], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var background: some View {
        RadialGradient(
            colors: [Color(hex: 0x5A2E5E), Color(hex: 0x2A1530), Color(hex: 0x140B17)],
            center: UnitPoint(x: 0.62, y: 0),
            startRadius: 0,
            endRadius: 1200
        )
        .ignoresSafeArea()
    }
}

struct CardModifier: ViewModifier {
    var padding: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(NV.card))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(NV.stroke))
    }
}

extension View {
    func nvCard(padding: CGFloat = 18) -> some View { modifier(CardModifier(padding: padding)) }
}

struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 44
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(NV.onAccent)
            .padding(.horizontal, 20)
            .frame(height: height)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(NV.accent))
            .shadow(color: NV.lilac.opacity(0.45), radius: 14)
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct ChipButtonStyle: ButtonStyle {
    var highlighted = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14))
            .foregroundStyle(NV.ink)
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(highlighted ? NV.lilac.opacity(0.16) : Color.white.opacity(0.07))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(highlighted ? NV.lilac.opacity(0.45) : NV.stroke)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14))
            .foregroundStyle(NV.ink)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.white.opacity(0.12)))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Section title used at the top of each screen.
struct ScreenHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 30, weight: .semibold)).foregroundStyle(NV.ink)
            Text(subtitle).font(.system(size: 15)).foregroundStyle(NV.muted)
        }
    }
}

struct Swatch: View {
    let color: Color
    var size: CGFloat = 36
    var body: some View {
        RoundedRectangle(cornerRadius: size / 4.5, style: .continuous)
            .fill(color)
            .frame(width: size, height: size)
            .overlay(RoundedRectangle(cornerRadius: size / 4.5).stroke(Color.white.opacity(0.12)))
    }
}
