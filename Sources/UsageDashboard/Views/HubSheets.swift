import SwiftUI

// MARK: - Quota Calibration Sheet

struct CalibrationSheet: View {
    @Bindable var store: TelemetryStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("CALIBRATE // 額度與滾動視窗上限設定")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textPrimary)
                Spacer()
                Button("完成") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .tint(TelemetryTheme.neonEmerald)
            }

            Toggle("啟用自動刷新 (每 15 秒)", isOn: $store.autoRefreshEnabled)
            Toggle("顯示桌面懸浮膠囊 (Floating HUD)", isOn: $store.isFloatingPillVisible)

            Divider().overlay(TelemetryTheme.borderSubtle)

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(AgentProvider.allCases) { provider in
                        providerCalibrationRow(provider)
                    }
                }
            }
            .frame(maxHeight: 340)

            HStack {
                Button("恢復預設上限") {
                    var defaults: [AgentProvider: AgentQuotaConfig] = [:]
                    for p in AgentProvider.allCases {
                        defaults[p] = AgentQuotaConfig.defaultConfig(for: p)
                    }
                    store.quotaConfigs = defaults
                }
                .foregroundStyle(TelemetryTheme.textSecondary)
                Spacer()
                Text("單位：百萬 Tokens (M)")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textMuted)
            }
        }
        .padding(18)
        .frame(width: 540)
        .background(TelemetryTheme.bgVoid)
        .preferredColorScheme(.dark)
    }

    private func providerCalibrationRow(_ provider: AgentProvider) -> some View {
        let config = store.quotaConfigs[provider] ?? AgentQuotaConfig.defaultConfig(for: provider)

        let binding5h = Binding<Double>(
            get: { Double(config.fiveHourTokenLimit) / 1_000_000.0 },
            set: { newVal in
                var updated = config
                updated.fiveHourTokenLimit = max(1, Int(newVal.rounded())) * 1_000_000
                store.quotaConfigs[provider] = updated
            }
        )

        let binding7d = Binding<Double>(
            get: { Double(config.weeklyTokenLimit) / 1_000_000.0 },
            set: { newVal in
                var updated = config
                updated.weeklyTokenLimit = max(1, Int(newVal.rounded())) * 1_000_000
                store.quotaConfigs[provider] = updated
            }
        )

        let bindingCached = Binding<Bool>(
            get: { config.includeCachedInQuota },
            set: { newVal in
                var updated = config
                updated.includeCachedInQuota = newVal
                store.quotaConfigs[provider] = updated
            }
        )

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Circle().fill(provider.accentColor).frame(width: 7, height: 7)
                Text(provider.displayName)
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Toggle("含快取總量", isOn: bindingCached)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
            }

            HStack(spacing: 14) {
                HStack {
                    Text("5H 上限 (M):")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(TelemetryTheme.textSecondary)
                    TextField("20", value: binding5h, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                }

                HStack {
                    Text("7D 上限 (M):")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(TelemetryTheme.textSecondary)
                    TextField("100", value: binding7d, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 70)
                }
            }
        }
        .padding(12)
        .telemetryCard(cornerRadius: 10)
    }
}

// MARK: - Pricing Rates Sheet

struct RatesEditorSheet: View {
    @Bindable var store: TelemetryStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("RATES // API 等值單價表 ($ / 1M Tokens)")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textPrimary)
                Spacer()
                Button("完成") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .tint(TelemetryTheme.neonCyan)
            }

            HStack {
                Text("匯率 1 USD =")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textSecondary)
                TextField("7.83", value: $store.hkdPerUSD, format: .number.precision(.fractionLength(2)))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 72)
                Text("HKD (Codex 預設 USD，其餘預設 HKD)")
                    .font(.system(size: 11))
                    .foregroundStyle(TelemetryTheme.textMuted)
            }

            ScrollView {
                VStack(spacing: 8) {
                    ForEach($store.priceRates) { $rate in
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rate.displayLabel)
                                    .font(.system(size: 12, weight: .semibold))
                                Text("match: \(rate.pattern)")
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundStyle(TelemetryTheme.textMuted)
                            }
                            .frame(width: 155, alignment: .leading)

                            rateField("IN $", value: $rate.inputPerMillionUSD)
                            rateField("CACHE $", value: $rate.cachedPerMillionUSD)
                            rateField("OUT $", value: $rate.outputPerMillionUSD)
                        }
                        .padding(10)
                        .telemetryCard(cornerRadius: 8)
                    }
                }
            }
            .frame(maxHeight: 340)

            HStack {
                Button("恢復預設單價") {
                    store.priceRates = ModelPriceRate.defaults
                    store.hkdPerUSD = 7.83
                }
                .foregroundStyle(TelemetryTheme.textSecondary)
                Spacer()
            }
        }
        .padding(18)
        .frame(width: 600)
        .background(TelemetryTheme.bgVoid)
        .preferredColorScheme(.dark)
    }

    private func rateField(_ title: String, value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(TelemetryTheme.textMuted)
            TextField("0", value: value, format: .number.precision(.fractionLength(2...3)))
                .textFieldStyle(.roundedBorder)
                .frame(width: 82)
        }
    }
}

// MARK: - Diagnostics & Log Paths Sheet

struct DiagnosticsSheet: View {
    @Bindable var store: TelemetryStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("DIAG // 本地日誌來源與權限診斷")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textPrimary)
                Spacer()
                Button("完成") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .tint(TelemetryTheme.neonPurple)
            }

            Toggle("Sample Preview Mode (顯示模擬資料以預覽所有圖表)", isOn: Binding(
                get: { store.isSamplePreviewActive },
                set: { store.toggleSamplePreview($0) }
            ))

            VStack(spacing: 8) {
                sourceRow(
                    title: "Antigravity Transcripts",
                    path: store.antigravityPath,
                    group: .antigravity,
                    diag: store.diagnostics.first(where: { $0.id == "antigravity" })
                )
                sourceRow(
                    title: "OpenAI Codex Sessions",
                    path: store.codexPath,
                    group: .codex,
                    diag: store.diagnostics.first(where: { $0.id == "codex" })
                )
                sourceRow(
                    title: "Gemini CLI Sessions",
                    path: store.geminiCLIPath,
                    group: .geminiCLI,
                    diag: store.diagnostics.first(where: { $0.id == "gemini_cli" })
                )
            }

            HStack {
                Button("恢復預設路徑") {
                    store.resetDirectoryPaths()
                }
                .foregroundStyle(TelemetryTheme.textSecondary)

                Spacer()

                Button("立即重新掃描") {
                    store.refreshNow()
                }
            }
        }
        .padding(18)
        .frame(width: 620)
        .background(TelemetryTheme.bgVoid)
        .preferredColorScheme(.dark)
    }

    private func sourceRow(title: String, path: String, group: AgentGroup, diag: LogSourceDiagnostic?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TelemetryTheme.textPrimary)

                if let diag {
                    TelemetryBadge(
                        text: diag.readable ? "READABLE" : (diag.exists ? "NO ACCESS" : "MISSING"),
                        color: diag.readable ? TelemetryTheme.neonEmerald : TelemetryTheme.neonAmber
                    )
                    Text("\(diag.filesScanned) files · \(diag.eventsParsed) events")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(TelemetryTheme.textSecondary)
                }

                Spacer()

                Button("選擇目錄 / 授權") {
                    store.pickDirectory(for: group)
                }
                .font(.system(size: 11))
            }

            Text(path)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(TelemetryTheme.textMuted)
                .textSelection(.enabled)

            if let diag, diag.note != "OK" {
                Text(diag.note)
                    .font(.system(size: 10))
                    .foregroundStyle(TelemetryTheme.neonAmber)
            }
        }
        .padding(11)
        .telemetryCard(cornerRadius: 10)
    }
}
