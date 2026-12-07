import SwiftUI

struct FloatingPillView: View {
    @Bindable var store: TelemetryStore
    var onOpenHub: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            // Drag grip
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(TelemetryTheme.textMuted)
                .help("Drag to reposition floating HUD")

            ForEach(AgentProvider.allCases) { provider in
                let snap = store.quotaSnapshot(for: provider)
                let primaryPct = provider == .codex ? snap.remaining7dPercent : snap.remaining5hPercent
                Button {
                    store.selectProviderCard(provider)
                    onOpenHub()
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(provider.accentColor)
                            .frame(width: 6, height: 6)
                        Text(provider == .codex ? "X·7D" : provider.pillAbbrev)
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(TelemetryTheme.textSecondary)
                        Text(TelemetryFormat.compactPercent(primaryPct))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(provider.accentColor)
                    }
                }
                .buttonStyle(.plain)
                .help("\(provider.displayName): 5h \(TelemetryFormat.compactPercent(snap.remaining5hPercent)) · 7d \(TelemetryFormat.compactPercent(snap.remaining7dPercent)) (\(TelemetryFormat.tokens(snap.used7dTokens)) / \(TelemetryFormat.tokens(snap.limit7dTokens)))")
            }

            Divider()
                .frame(height: 14)
                .overlay(TelemetryTheme.borderStrong)

            if store.unreadCount > 0 {
                Button {
                    onOpenHub()
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(TelemetryTheme.neonMagenta)
                            .frame(width: 6, height: 6)
                        Text("\(store.unreadCount)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(TelemetryTheme.neonMagenta)
                    }
                }
                .buttonStyle(.plain)
                .help("\(store.unreadCount) unread sessions")
            }

            Button {
                store.refreshNow()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(TelemetryTheme.textSecondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(TelemetryTheme.bgElevated))
                    .overlay(Circle().strokeBorder(TelemetryTheme.borderStrong, lineWidth: 0.8))
                    .rotationEffect(.degrees(store.isRefreshing ? 360 : 0))
            }
            .buttonStyle(.plain)
            .help("Refresh telemetry")

            Button {
                onOpenHub()
            } label: {
                Image(systemName: "arrow.up.right.square")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(TelemetryTheme.neonCyan)
            }
            .buttonStyle(.plain)
            .help("Open AI Dashboard")

            Button {
                store.isFloatingPillVisible = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(TelemetryTheme.textMuted)
            }
            .buttonStyle(.plain)
            .help("Hide Mini Mode")
            .accessibilityLabel("Hide Mini Mode")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(Color(hex: 0x0C0E15, alpha: 0.94))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(TelemetryTheme.borderStrong.opacity(0.9), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.55), radius: 12, x: 0, y: 6)
        .padding(6)
    }
}
