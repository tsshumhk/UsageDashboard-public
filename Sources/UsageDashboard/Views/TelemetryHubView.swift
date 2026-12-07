import SwiftUI

struct TelemetryHubView: View {
    @Bindable var store: TelemetryStore

    @State private var showCalibrate = false
    @State private var showRates = false
    @State private var showDiag = false

    var body: some View {
        ZStack {
            TelemetryAmbientBackdrop()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    topBar

                    agentDeckSection

                    selectedAgentBanner

                    RollingQuotaDetailStrip(
                        provider: store.selectedProviderForBanner,
                        snapshot: store.quotaSnapshot(for: store.selectedProviderForBanner),
                        includeCached: (store.quotaConfigs[store.selectedProviderForBanner] ?? AgentQuotaConfig.defaultConfig(for: store.selectedProviderForBanner)).includeCachedInQuota,
                        onCalibrate: { showCalibrate = true }
                    )

                    filterToolbar

                    KPICardsRow(store: store)

                    PlatformCostComparisonView(store: store) {
                        showRates = true
                    }

                    HStack(alignment: .top, spacing: 14) {
                        ModelDistributionCard(store: store)
                        UsageSpectrumAndSessionsCard(store: store)
                            .frame(width: 390)
                    }
                }
                .padding(20)
            }
        }
        .frame(minWidth: 1080, minHeight: 740)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showCalibrate) {
            CalibrationSheet(store: store)
        }
        .sheet(isPresented: $showRates) {
            RatesEditorSheet(store: store)
        }
        .sheet(isPresented: $showDiag) {
            DiagnosticsSheet(store: store)
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: 14) {
            HStack(spacing: 10) {
                topActionButton(store.hubGridMode ? "GRID VIEW" : "LIST VIEW") {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        store.hubGridMode.toggle()
                    }
                }

                HStack(spacing: 6) {
                    Text("Mini Mode")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(store.isFloatingPillVisible ? TelemetryTheme.neonCyan : TelemetryTheme.textSecondary)
                    Toggle("Mini Mode", isOn: $store.isFloatingPillVisible)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .tint(TelemetryTheme.neonCyan)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(TelemetryTheme.bgSurface.opacity(0.7))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(store.isFloatingPillVisible ? TelemetryTheme.neonCyan.opacity(0.55) : TelemetryTheme.borderSubtle, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }

            Spacer()

            VStack(spacing: 3) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(TelemetryTheme.neonEmerald)
                    Text("USAGE")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .tracking(2.5)
                        .foregroundStyle(TelemetryTheme.textPrimary)
                }
                Text("— AI DASHBOARD —")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .tracking(1.6)
                    .foregroundStyle(TelemetryTheme.textMuted)
            }

            Spacer()

            HStack(spacing: 10) {
                if store.isSamplePreviewActive {
                    TelemetryBadge(text: "DEMO PREVIEW", color: TelemetryTheme.neonMagenta)
                }

                topActionButton("RATES") { showRates = true }
                topActionButton("DIAG") { showDiag = true }
                topActionButton("CALIBRATE") { showCalibrate = true }

                Button {
                    store.refreshNow()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise")
                        Text("REFRESH")
                    }
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.neonEmerald)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(TelemetryTheme.neonEmerald.opacity(0.12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(TelemetryTheme.neonEmerald.opacity(0.45), lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func topActionButton(_ title: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 10, weight: .bold, design: .monospaced))
            .tracking(0.8)
            .foregroundStyle(active ? TelemetryTheme.neonCyan : TelemetryTheme.textSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(TelemetryTheme.bgSurface.opacity(0.7))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(active ? TelemetryTheme.neonCyan.opacity(0.55) : TelemetryTheme.borderSubtle, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .buttonStyle(.plain)
    }

    // MARK: - Agent Deck

    @ViewBuilder
    private var agentDeckSection: some View {
        if store.hubGridMode {
            HStack(spacing: 12) {
                ForEach(AgentProvider.allCases) { provider in
                    let snap = store.quotaSnapshot(for: provider)
                    let events24h = store.events(for: provider, in: .twentyFourHours)
                    let costUSD = events24h.reduce(0.0) { $0 + store.costBreakdown(for: $1).totalUSD }
                    AgentDeckCard(
                        provider: provider,
                        snapshot: snap,
                        cost24hUSD: costUSD,
                        formattedCost: store.formatCost(costUSD, for: provider),
                        isSelected: store.selectedProviderForBanner == provider,
                        onTap: {
                            store.selectProviderCard(provider)
                        }
                    )
                }
            }
        } else {
            VStack(spacing: 8) {
                ForEach(AgentProvider.allCases) { provider in
                    let snap = store.quotaSnapshot(for: provider)
                    let events24h = store.events(for: provider, in: .twentyFourHours)
                    let costUSD = events24h.reduce(0.0) { $0 + store.costBreakdown(for: $1).totalUSD }
                    AgentDeckListRow(
                        provider: provider,
                        snapshot: snap,
                        formattedCost: store.formatCost(costUSD, for: provider),
                        isSelected: store.selectedProviderForBanner == provider,
                        onTap: {
                            store.selectProviderCard(provider)
                        }
                    )
                }
            }
        }
    }

    // MARK: - Selected Agent Banner

    private var selectedAgentBanner: some View {
        let provider = store.selectedProviderForBanner
        return HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(provider.indexBadge) / 0\(AgentProvider.allCases.count)")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textMuted)
                Text(provider.bannerTitle)
                    .font(.system(size: 28, weight: .bold, design: .monospaced))
                    .tracking(2.5)
                    .foregroundStyle(TelemetryTheme.textPrimary)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Text("LAST SYNC \(formattedTime(store.lastUpdated))")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textMuted)
                Text("AUTO-REFRESH: \(store.autoRefreshEnabled ? "15S ON" : "OFF")")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(store.autoRefreshEnabled ? TelemetryTheme.neonEmerald : TelemetryTheme.textMuted)
            }
        }
        .padding(.top, 2)
    }

    // MARK: - Filter Toolbar

    private var filterToolbar: some View {
        HStack(spacing: 8) {
            ForEach(AgentGroup.allCases) { group in
                let active = store.selectedGroup == group
                Button {
                    store.selectGroup(group)
                } label: {
                    Text(group.label)
                        .font(.system(size: 11, weight: active ? .bold : .medium, design: .monospaced))
                        .foregroundStyle(active ? TelemetryTheme.textPrimary : TelemetryTheme.textSecondary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(active ? TelemetryTheme.bgElevated : TelemetryTheme.bgSurface.opacity(0.65))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(active ? TelemetryTheme.textPrimary.opacity(0.6) : TelemetryTheme.borderSubtle, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Spacer()

            HStack(spacing: 4) {
                ForEach(TimeRangeFilter.allCases) { range in
                    let active = store.selectedTimeRange == range
                    Button {
                        store.selectedTimeRange = range
                    } label: {
                        Text(range.label)
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(active ? TelemetryTheme.textPrimary : TelemetryTheme.textMuted)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(active ? TelemetryTheme.bgElevated : TelemetryTheme.bgSurface.opacity(0.6))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .strokeBorder(active ? TelemetryTheme.neonCyan.opacity(0.7) : TelemetryTheme.borderSubtle, lineWidth: 1)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            Menu {
                ForEach(CurrencyDisplayMode.allCases) { mode in
                    Button {
                        store.currencyMode = mode
                    } label: {
                        if store.currencyMode == mode {
                            Label(mode.shortLabel, systemImage: "checkmark")
                        } else {
                            Text(mode.shortLabel)
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Text(store.currencyMode.shortLabel)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9))
                }
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .foregroundStyle(TelemetryTheme.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(TelemetryTheme.bgElevated)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(TelemetryTheme.borderStrong, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
    }

    private func formattedTime(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm:ss"
        return fmt.string(from: date)
    }
}
