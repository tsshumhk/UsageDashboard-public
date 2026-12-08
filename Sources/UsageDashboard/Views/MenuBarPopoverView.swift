import SwiftUI

struct MenuBarPopoverView: View {
    @Bindable var store: TelemetryStore
    var onOpenHub: () -> Void

    @State private var activityCollapsed = false

    private var timeFormatted: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: store.lastUpdated)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            headerBar

            controlsBar
            officialQuotaControls

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(AgentProvider.allCases) { provider in
                        quotaCard(for: provider)
                    }
                }
            }
            .frame(maxHeight: 420)

            activitySection

            footerBar
        }
        .padding(14)
        .frame(width: 400)
        .background(TelemetryTheme.bgVoid)
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            Text("USAGE DASHBOARD")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .tracking(1.1)
                .foregroundStyle(TelemetryTheme.textPrimary)

            if store.isSamplePreviewActive {
                TelemetryBadge(text: "DEMO", color: TelemetryTheme.neonMagenta)
            }

            Spacer()

            Text(timeFormatted)
                .font(.system(size: 11, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(TelemetryTheme.textMuted)

            Button {
                store.refreshNow()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Refresh")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(TelemetryTheme.textPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(TelemetryTheme.bgElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(TelemetryTheme.borderSubtle, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private var controlsBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "capsule.portrait")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(store.isFloatingPillVisible ? TelemetryTheme.neonCyan : TelemetryTheme.textMuted)
                Text("Mini Mode")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(TelemetryTheme.textSecondary)
                Toggle("Mini Mode", isOn: $store.isFloatingPillVisible)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(TelemetryTheme.neonCyan)
            }

            Spacer()

            DisplayCurrencyMenu(store: store, compact: true)

            HStack(spacing: 5) {
                Circle().fill(Color(.sRGB, red: 0.90, green: 0.50, blue: 0.92)).frame(width: 5, height: 5)
                Text("5H")
                Circle().fill(Color(.sRGB, red: 0.35, green: 0.67, blue: 0.95)).frame(width: 5, height: 5)
                Text("7D")
            }
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundStyle(TelemetryTheme.textMuted)

            HStack(spacing: 6) {
                Text("Auto 15s")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textMuted)
                Toggle("", isOn: $store.autoRefreshEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .tint(TelemetryTheme.neonEmerald)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .telemetryCard(cornerRadius: 8, fillColor: TelemetryTheme.bgSurface.opacity(0.8))
    }


    private func quotaSources(for provider: AgentProvider) -> some View {
        let readings = store.providerQuotaReadings(for: provider)
        let now = Date()
        return VStack(alignment: .leading, spacing: 3) {
            if !store.isSamplePreviewActive, provider != .geminiCLI {
                quotaSourceLine("5H", reading: readings.fiveHour, provider: provider, now: now)
                quotaSourceLine("7D", reading: readings.sevenDay, provider: provider, now: now)
            }
            if store.isSamplePreviewActive {
                Text("Demo data")
            } else {
                Text("Bars above: local estimates · checked \(store.lastUpdated.formatted(date: .abbreviated, time: .shortened))")
            }
        }
        .font(.system(size: 9, weight: .medium))
        .foregroundStyle(TelemetryTheme.textSecondary)
    }

    private func quotaSourceLine(_ label: String, reading: ProviderQuotaWindow?, provider: AgentProvider, now: Date) -> some View {
        let source = provider == .codex ? "Codex snapshot" : "Google quota"
        let maxAge: TimeInterval = provider == .codex ? 3600 : 900
        let detail: String
        if let reading {
            let checked = reading.observedAt.formatted(date: .abbreviated, time: .shortened)
            if reading.isCurrent(at: now, maxAge: maxAge) {
                let reset = reading.resetsAt.map { " · resets \($0.formatted(date: .abbreviated, time: .shortened))" } ?? ""
                detail = "\(source): \(TelemetryFormat.compactPercent(reading.remaining)) · \(checked)\(reset)"
            } else {
                detail = "\(source) stale · \(checked)"
            }
        } else {
            detail = "\(source) unavailable"
        }
        return Text("\(label) · \(detail)")
            .fixedSize(horizontal: false, vertical: true)
    }

    private var officialQuotaControls: some View {
        HStack(spacing: 8) {
            Button {
                store.checkAntigravityQuota()
            } label: {
                Label(store.isCheckingAntigravityQuota ? "Checking…" : "Check Antigravity Quota", systemImage: "arrow.clockwise")
                    .font(.system(size: 10, weight: .semibold))
            }
            .buttonStyle(.bordered)
            .disabled(store.isCheckingAntigravityQuota || store.isSamplePreviewActive)

            if let notice = store.antigravityQuotaNotice, !store.isSamplePreviewActive {
                Text(notice)
                    .font(.system(size: 9))
                    .foregroundStyle(TelemetryTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func quotaCard(for provider: AgentProvider) -> some View {
        let snap = store.quotaSnapshot(for: provider)
        let events24h = store.events(for: provider, in: .twentyFourHours)
        let cost24hUSD = events24h.reduce(0.0) { $0 + store.costBreakdown(for: $1).totalUSD }
        let isWeeklyPrimary = (provider == .codex)

        return Button {
            store.selectProviderCard(provider)
            onOpenHub()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(provider.accentColor)
                        .frame(width: 6, height: 6)

                    Text(provider.displayName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(TelemetryTheme.textPrimary)
                        .lineLimit(1)

                    TelemetryBadge(
                        text: snap.statusLabel,
                        color: snap.calls7d > 0 ? provider.accentColor : TelemetryTheme.textMuted
                    )

                    Spacer()

                    HStack(spacing: 4) {
                        if isWeeklyPrimary {
                            Text("7D")
                                .foregroundStyle(TelemetryTheme.textSecondary)
                            Text(TelemetryFormat.compactPercent(snap.remaining7dPercent))
                                .foregroundStyle(provider.accentColor)
                            Text("· 5h")
                                .foregroundStyle(TelemetryTheme.textMuted)
                            Text(TelemetryFormat.compactPercent(snap.remaining5hPercent))
                                .foregroundStyle(TelemetryTheme.textSecondary)
                        } else {
                            Text("5h")
                                .foregroundStyle(TelemetryTheme.textSecondary)
                            Text(TelemetryFormat.compactPercent(snap.remaining5hPercent))
                                .foregroundStyle(provider.accentColor)
                            Text("/ 7D")
                                .foregroundStyle(TelemetryTheme.textSecondary)
                            Text(TelemetryFormat.compactPercent(snap.remaining7dPercent))
                                .foregroundStyle(TelemetryTheme.textPrimary)
                        }
                    }
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                }

                if isWeeklyPrimary {
                    // Codex: 7-day limit primary + 5h secondary
                    quotaBarRow(
                        label: "7D",
                        percent: snap.remaining7dPercent,
                        detail: "\(TelemetryFormat.tokens(snap.used7dTokens))/\(TelemetryFormat.tokens(snap.limit7dTokens))",
                        color: provider.accentColor,
                        height: 6
                    )
                    quotaBarRow(
                        label: "5H",
                        percent: snap.remaining5hPercent,
                        detail: "\(TelemetryFormat.tokens(snap.used5hTokens))/\(TelemetryFormat.tokens(snap.limit5hTokens))",
                        color: provider.accentColor.opacity(0.5),
                        height: 3
                    )
                } else {
                    quotaBarRow(
                        label: "5H",
                        percent: snap.remaining5hPercent,
                        detail: "\(TelemetryFormat.tokens(snap.used5hTokens))/\(TelemetryFormat.tokens(snap.limit5hTokens))",
                        color: provider.accentColor,
                        height: 5
                    )
                    quotaBarRow(
                        label: "7D",
                        percent: snap.remaining7dPercent,
                        detail: "\(TelemetryFormat.tokens(snap.used7dTokens))/\(TelemetryFormat.tokens(snap.limit7dTokens))",
                        color: provider.accentColor.opacity(0.55),
                        height: 4
                    )
                }

                quotaSources(for: provider)

                HStack {
                    let resetDate = isWeeklyPrimary ? snap.release7dDate : snap.release5hDate
                    let activeCalls = isWeeklyPrimary ? snap.calls7d : snap.calls5h
                    let resetText = activeCalls == 0
                        ? "EST. FULL"
                        : "\(isWeeklyPrimary ? "EST. 7D RESET" : "EST. RESET") \(TelemetryFormat.countdown(until: resetDate))"
                    Text(resetText)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(TelemetryTheme.textMuted)

                    Spacer()

                    Text("24H \(store.formatCost(cost24hUSD, for: provider))")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(TelemetryTheme.textSecondary)

                    Text("·")
                        .foregroundStyle(TelemetryTheme.textMuted)

                    Text(isWeeklyPrimary ? "7D CALLS \(snap.calls7d)" : "5H CALLS \(snap.calls5h)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(TelemetryTheme.textMuted)
                }
            }
            .padding(10)
            .telemetryCard(cornerRadius: 10)
        }
        .buttonStyle(.plain)
    }

    private func quotaBarRow(label: String, percent: Double, detail: String, color: Color, height: CGFloat) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(TelemetryTheme.textMuted)
                .frame(width: 16, alignment: .leading)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(TelemetryTheme.bgElevated)
                    Capsule()
                        .fill(color)
                        .frame(width: max(4, geo.size.width * (percent / 100.0)))
                }
            }
            .frame(height: height)

            Text(detail)
                .font(.system(size: 9, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(TelemetryTheme.textMuted)
                .frame(width: 78, alignment: .trailing)
        }
    }

    private var activitySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        activityCollapsed.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: activityCollapsed ? "chevron.right" : "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(TelemetryTheme.textSecondary)
                        Text("Activity")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(TelemetryTheme.textSecondary)
                    }
                }
                .buttonStyle(.plain)

                if store.unreadCount > 0 {
                    TelemetryBadge(text: "\(store.unreadCount) unread", color: TelemetryTheme.neonMagenta)
                }

                Spacer()

                if store.unreadCount > 0 {
                    Button("Mark all read") {
                        store.markAllRead()
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(TelemetryTheme.textSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(TelemetryTheme.bgElevated)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(TelemetryTheme.borderSubtle, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .buttonStyle(.plain)
                }

                Button(activityCollapsed ? "Expand" : "Collapse") {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        activityCollapsed.toggle()
                    }
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(TelemetryTheme.textSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(TelemetryTheme.bgElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .strokeBorder(TelemetryTheme.borderSubtle, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                .buttonStyle(.plain)
            }

            if !activityCollapsed {
                if store.activityFeed.isEmpty {
                    Text("No local activity yet. Open the dashboard to check log paths or preview demo data.")
                        .font(.system(size: 11))
                        .foregroundStyle(TelemetryTheme.textMuted)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 12)
                        .telemetryCard(cornerRadius: 8)
                } else {
                    ScrollView {
                        VStack(spacing: 5) {
                            ForEach(store.activityFeed.prefix(6)) { item in
                                activityRow(item)
                            }
                        }
                    }
                    .frame(maxHeight: 205)
                }
            }
        }
    }

    private func activityRow(_ item: SessionActivityItem) -> some View {
        Button {
            store.markRead(sessionId: item.id, at: item.lastActiveAt)
            store.selectProviderCard(item.provider)
            onOpenHub()
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(item.isUnread ? TelemetryTheme.neonMagenta : TelemetryTheme.textMuted.opacity(0.45))
                    .frame(width: 6, height: 6)

                Text(item.provider.cardCode)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(item.provider.accentColor)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(item.provider.accentColor.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                Text(item.title)
                    .font(.system(size: 11, weight: item.isUnread ? .semibold : .regular))
                    .foregroundStyle(item.isUnread ? TelemetryTheme.textPrimary : TelemetryTheme.textSecondary)
                    .lineLimit(1)

                Spacer()

                if item.isUnread {
                    Text("Unread")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(TelemetryTheme.neonMagenta)
                } else {
                    Text(TelemetryFormat.relativeTime(from: item.lastActiveAt))
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(TelemetryTheme.textMuted)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .telemetryCard(
                cornerRadius: 8,
                borderColor: item.isUnread ? TelemetryTheme.neonMagenta.opacity(0.55) : TelemetryTheme.borderSubtle,
                fillColor: item.isUnread ? TelemetryTheme.neonMagenta.opacity(0.06) : TelemetryTheme.bgSurface
            )
        }
        .buttonStyle(.plain)
    }

    private var footerBar: some View {
        HStack {
            let split = store.summary24hSplitCost
            let tokensText = TelemetryFormat.tokens(store.summary24hTokens)

            Group {
                switch store.currencyMode {
                case .splitNative:
                    Text("24H \(tokensText) · Codex \(TelemetryFormat.currency(split.codexUSD, code: .usd, hkdPerUSD: store.hkdPerUSD)) · Other \(TelemetryFormat.currency(split.nonCodexHKD / store.hkdPerUSD, code: .hkd, hkdPerUSD: store.hkdPerUSD))")
                case .hkdOnly:
                    let totalUSD = split.codexUSD + (split.nonCodexHKD / store.hkdPerUSD)
                    Text("24H \(tokensText) · ≈ \(TelemetryFormat.currency(totalUSD, code: .hkd, hkdPerUSD: store.hkdPerUSD))")
                case .usdOnly:
                    let totalUSD = split.codexUSD + (split.nonCodexHKD / store.hkdPerUSD)
                    Text("24H \(tokensText) · ≈ \(TelemetryFormat.currency(totalUSD, code: .usd, hkdPerUSD: store.hkdPerUSD))")
                }
            }
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(TelemetryTheme.textSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)

            Spacer()

            Button {
                onOpenHub()
            } label: {
                HStack(spacing: 4) {
                    Text("OPEN DASHBOARD")
                    Image(systemName: "arrow.up.right")
                }
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(TelemetryTheme.textPrimary)
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }
}
