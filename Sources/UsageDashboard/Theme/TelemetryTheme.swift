import SwiftUI

enum TelemetryTheme {
    static let bgVoid = Color(hex: 0x090A0F)
    static let bgSurface = Color(hex: 0x10121A)
    static let bgElevated = Color(hex: 0x161924)
    static let borderSubtle = Color(hex: 0x242838)
    static let borderStrong = Color(hex: 0x353B52)

    static let textPrimary = Color(hex: 0xF3F4F8)
    static let textSecondary = Color(hex: 0x9CA3AF)
    static let textMuted = Color(hex: 0x6B7280)

    static let neonEmerald = Color(hex: 0x22F3A8)
    static let neonCyan = Color(hex: 0x38BDF8)
    static let neonAmber = Color(hex: 0xF59E0B)
    static let neonPurple = Color(hex: 0xA855F7)
    static let neonMagenta = Color(hex: 0xEC4899)
}

struct TelemetryAmbientBackdrop: View {
    var body: some View {
        ZStack {
            TelemetryTheme.bgVoid

            RadialGradient(
                colors: [TelemetryTheme.neonMagenta.opacity(0.22), .clear],
                center: .topLeading,
                startRadius: 20,
                endRadius: 520
            )
            RadialGradient(
                colors: [TelemetryTheme.neonCyan.opacity(0.14), .clear],
                center: .topTrailing,
                startRadius: 20,
                endRadius: 480
            )
            RadialGradient(
                colors: [TelemetryTheme.neonEmerald.opacity(0.10), .clear],
                center: .bottomTrailing,
                startRadius: 20,
                endRadius: 500
            )
        }
        .ignoresSafeArea()
    }
}

struct TelemetryCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 12
    var borderColor: Color = TelemetryTheme.borderSubtle
    var fillColor: Color = TelemetryTheme.bgSurface.opacity(0.92)

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fillColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1)
            )
    }
}

extension View {
    func telemetryCard(
        cornerRadius: CGFloat = 12,
        borderColor: Color = TelemetryTheme.borderSubtle,
        fillColor: Color = TelemetryTheme.bgSurface.opacity(0.92)
    ) -> some View {
        modifier(TelemetryCardModifier(
            cornerRadius: cornerRadius,
            borderColor: borderColor,
            fillColor: fillColor
        ))
    }
}

struct TelemetryBadge: View {
    let text: String
    var color: Color = TelemetryTheme.neonEmerald

    var body: some View {
        Text(text)
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .tracking(0.6)
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.12))
            .overlay(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(color.opacity(0.45), lineWidth: 0.8)
            )
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}
