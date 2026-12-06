import SwiftUI

// MARK: - Circular Ring Gauge Card (Image 3 style)

struct AgentDeckCard: View {
    let provider: AgentProvider
    let snapshot: QuotaWindowSnapshot
    let cost24hUSD: Double
    let formattedCost: String
    let isSelected: Bool
    var onTap: () -> Void

    private var isWeeklyPrimary: Bool {
        provider == .codex
    }

    var body: some View {
        let ringPercent = isWeeklyPrimary ? snapshot.remaining7dPercent : snapshot.remaining5hPercent
        let ringLabel = snapshot.calls7d > 0
            ? (isWeeklyPrimary ? "7D WEEKLY LIMIT" : "5H ROLLING")
            : "NO 7D ACTIVITY"

        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 10) {
                // Header index + code
                HStack {
                    Text("\(provider.indexBadge) \(provider.cardCode)")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(isSelected ? provider.accentColor : TelemetryTheme.textSecondary)
                    Spacer()
                    Circle()
                        .fill(snapshot.calls7d > 0 ? provider.accentColor : TelemetryTheme.textMuted.opacity(0.4))
                        .frame(width: 6, height: 6)
                }

                // Status badge + ring
                VStack(spacing: 10) {
                    HStack {
                        TelemetryBadge(
                            text: snapshot.statusLabel,
                            color: snapshot.calls7d > 0 ? provider.accentColor : TelemetryTheme.textMuted
                        )
                        Spacer()
                        if isWeeklyPrimary {
                            TelemetryBadge(text: "7D", color: provider.accentColor)
                        }
                    }

                    ZStack {
                        Circle()
                            .stroke(TelemetryTheme.bgElevated, lineWidth: 5)
                            .frame(width: 68, height: 68)

                        Circle()
                            .trim(from: 0, to: snapshot.calls7d > 0 ? max(0.02, ringPercent / 100.0) : 0)
                            .stroke(
                                provider.accentColor,
                                style: StrokeStyle(lineWidth: 5, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .frame(width: 68, height: 68)

                        Text(snapshot.calls7d > 0 ? TelemetryFormat.compactPercent(ringPercent) : "IDLE")
                            .font(.system(size: snapshot.calls7d > 0 ? 15 : 12, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(snapshot.calls7d > 0 ? TelemetryTheme.textPrimary : TelemetryTheme.textMuted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)

                    Text(ringLabel)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .tracking(0.8)
                        .foregroundStyle(isWeeklyPrimary ? provider.accentColor : TelemetryTheme.textMuted)
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [provider.accentColor.opacity(isSelected ? 0.14 : 0.06), TelemetryTheme.bgVoid.opacity(0.7)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(isSelected ? provider.accentColor.opacity(0.7) : TelemetryTheme.borderSubtle, lineWidth: 1)
                )

                // Explicit 7-Day Limit Bar on every card
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("7D LIMIT")
                            .foregroundStyle(TelemetryTheme.textMuted)
                        Spacer()
                        Text("\(TelemetryFormat.compactPercent(snapshot.remaining7dPercent)) · \(TelemetryFormat.tokens(snapshot.used7dTokens))/\(TelemetryFormat.tokens(snapshot.limit7dTokens))")
                            .foregroundStyle(isWeeklyPrimary ? provider.accentColor : TelemetryTheme.textPrimary)
                    }
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(TelemetryTheme.bgVoid)
                            Capsule()
                                .fill(provider.accentColor.opacity(isWeeklyPrimary ? 1.0 : 0.75))
                                .frame(width: max(3, geo.size.width * (snapshot.remaining7dPercent / 100.0)))
                        }
                    }
                    .frame(height: 4)
                }

                // Footer stats
                VStack(spacing: 4) {
                    statRow(
                        isWeeklyPrimary ? "5H WINDOW" : "5H LEFT",
                        TelemetryFormat.compactPercent(snapshot.remaining5hPercent)
                    )
                    let resetTarget = isWeeklyPrimary ? snapshot.release7dDate : snapshot.release5hDate
                    let activeCalls = isWeeklyPrimary ? snapshot.calls7d : snapshot.calls5h
                    statRow(
                        isWeeklyPrimary ? "7D RESET" : "RESET",
                        activeCalls == 0 ? "FULL" : TelemetryFormat.countdown(until: resetTarget)
                    )
                    HStack {
                        Text("24H COST")
                            .foregroundStyle(TelemetryTheme.textMuted)
                        Spacer()
                        Text(formattedCost)
                            .foregroundStyle(cost24hUSD > 0 ? provider.accentColor : TelemetryTheme.textMuted)
                    }
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity)
            .telemetryCard(
                cornerRadius: 12,
                borderColor: isSelected ? provider.accentColor.opacity(0.8) : TelemetryTheme.borderSubtle
            )
        }
        .buttonStyle(.plain)
    }

    private func statRow(_ left: String, _ right: String) -> some View {
        HStack {
            Text(left)
                .foregroundStyle(TelemetryTheme.textMuted)
            Spacer()
            Text(right)
                .foregroundStyle(TelemetryTheme.textSecondary)
        }
        .font(.system(size: 10, weight: .medium, design: .monospaced))
        .monospacedDigit()
    }
}

// MARK: - List Mode Row

struct AgentDeckListRow: View {
    let provider: AgentProvider
    let snapshot: QuotaWindowSnapshot
    let formattedCost: String
    let isSelected: Bool
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 14) {
                Text(provider.indexBadge)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(provider.accentColor)

                Circle()
                    .fill(provider.accentColor)
                    .frame(width: 8, height: 8)

                Text(provider.displayName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(TelemetryTheme.textPrimary)
                    .frame(width: 190, alignment: .leading)

                TelemetryBadge(
                    text: snapshot.statusLabel,
                    color: snapshot.calls7d > 0 ? provider.accentColor : TelemetryTheme.textMuted
                )

                ProgressView(value: provider == .codex ? snapshot.remaining7dPercent : snapshot.remaining5hPercent, total: 100)
                    .tint(provider.accentColor)
                    .frame(maxWidth: 160)

                Text("7D \(TelemetryFormat.compactPercent(snapshot.remaining7dPercent)) (\(TelemetryFormat.tokens(snapshot.used7dTokens))/\(TelemetryFormat.tokens(snapshot.limit7dTokens))) · 5H \(TelemetryFormat.compactPercent(snapshot.remaining5hPercent))")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(TelemetryTheme.textPrimary)

                Spacer()

                Text("24H \(formattedCost)")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(provider.accentColor)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .telemetryCard(
                cornerRadius: 10,
                borderColor: isSelected ? provider.accentColor.opacity(0.8) : TelemetryTheme.borderSubtle
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Rolling 5H / 7D Window Detail Card (Image 1 style)

struct RollingQuotaDetailStrip: View {
    let provider: AgentProvider
    let snapshot: QuotaWindowSnapshot
    let includeCached: Bool
    var onCalibrate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(provider.displayName) estimated quota remaining")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TelemetryTheme.textPrimary)

                TelemetryBadge(
                    text: includeCached ? "Includes cache" : "Excludes cache",
                    color: TelemetryTheme.textSecondary
                )

                Spacer()

                Button(action: onCalibrate) {
                    HStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                        Text("Set Limits")
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(TelemetryTheme.textSecondary)
                    .padding(.horizontal, 9)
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

            HStack(spacing: 12) {
                if provider == .codex {
                    windowBox(
                        title: "Rolling 7-day window · Codex primary limit",
                        subtitle: "Codex 7D Rolling Limit",
                        remainingPct: snapshot.remaining7dPercent,
                        used: snapshot.used7dTokens,
                        limit: snapshot.limit7dTokens,
                        remaining: snapshot.remaining7dTokens,
                        calls: snapshot.calls7d,
                        releaseDate: snapshot.release7dDate,
                        highlight: true
                    )

                    windowBox(
                        title: "Rolling 5-hour window",
                        subtitle: "Short-term limit estimate",
                        remainingPct: snapshot.remaining5hPercent,
                        used: snapshot.used5hTokens,
                        limit: snapshot.limit5hTokens,
                        remaining: snapshot.remaining5hTokens,
                        calls: snapshot.calls5h,
                        releaseDate: snapshot.release5hDate,
                        highlight: false
                    )
                } else {
                    windowBox(
                        title: "Rolling 5-hour window",
                        subtitle: "Short-term limit estimate",
                        remainingPct: snapshot.remaining5hPercent,
                        used: snapshot.used5hTokens,
                        limit: snapshot.limit5hTokens,
                        remaining: snapshot.remaining5hTokens,
                        calls: snapshot.calls5h,
                        releaseDate: snapshot.release5hDate,
                        highlight: false
                    )

                    windowBox(
                        title: "Rolling 7-day window",
                        subtitle: "Weekly total estimate",
                        remainingPct: snapshot.remaining7dPercent,
                        used: snapshot.used7dTokens,
                        limit: snapshot.limit7dTokens,
                        remaining: snapshot.remaining7dTokens,
                        calls: snapshot.calls7d,
                        releaseDate: snapshot.release7dDate,
                        highlight: false
                    )
                }
            }
        }
        .padding(14)
        .telemetryCard(cornerRadius: 12)
    }

    private func windowBox(
        title: String,
        subtitle: String,
        remainingPct: Double,
        used: Int,
        limit: Int,
        remaining: Int,
        calls: Int,
        releaseDate: Date?,
        highlight: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(TelemetryTheme.textPrimary)
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(TelemetryTheme.textMuted)
                }
                Spacer()
                Text("Remaining: \(TelemetryFormat.compactPercent(remainingPct))")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(provider.accentColor)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(TelemetryTheme.bgVoid)
                    Capsule()
                        .fill(provider.accentColor)
                        .frame(width: max(4, geo.size.width * (remainingPct / 100.0)))
                }
            }
            .frame(height: 6)

            HStack {
                Text("Used: \(TelemetryFormat.tokens(used)) / Limit: \(TelemetryFormat.tokens(limit))")
                Spacer()
                Text("\(calls) \(calls == 1 ? "call" : "calls")")
            }
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(TelemetryTheme.textSecondary)

            HStack {
                Text("Estimated remaining: \(TelemetryFormat.tokens(remaining))")
                Spacer()
                if let releaseDate, calls > 0 {
                    Text("Oldest usage rolls off in \(TelemetryFormat.countdown(until: releaseDate))")
                } else {
                    Text("No usage in this window")
                }
            }
            .font(.system(size: 10))
            .foregroundStyle(TelemetryTheme.textMuted)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .telemetryCard(
            cornerRadius: 10,
            borderColor: highlight ? provider.accentColor.opacity(0.65) : TelemetryTheme.borderSubtle,
            fillColor: TelemetryTheme.bgElevated.opacity(0.65)
        )
    }
}

// MARK: - KPI Cards Row

struct KPICardsRow: View {
    @Bindable var store: TelemetryStore

    var body: some View {
        let cost = store.filteredCostAggregate
        let split = store.filteredSplitCostSummary

        HStack(spacing: 10) {
            costKPICard(cost: cost, split: split)

            kpiCard(
                title: "TOTAL TOKENS",
                value: TelemetryFormat.tokens(store.filteredTotalTokens),
                subtitle: "\(store.filteredEvents.count) CALLS · \(store.filteredSessionCount) SESSIONS",
                accent: TelemetryTheme.textPrimary
            )

            kpiCard(
                title: "CACHE HIT RATE",
                value: String(format: "%.1f%%", store.filteredCacheHitRate),
                subtitle: "READ \(TelemetryFormat.tokens(store.filteredCachedTokens))",
                accent: TelemetryTheme.textPrimary
            )

            kpiCard(
                title: "FRESH INPUT",
                value: TelemetryFormat.tokens(store.filteredFreshInputTokens),
                subtitle: "API \(formatMixedCost(cost.freshInputUSD, isCodexSelected: store.selectedGroup == .codex))",
                accent: TelemetryTheme.textPrimary
            )

            kpiCard(
                title: "MODEL OUTPUT",
                value: TelemetryFormat.tokens(store.filteredOutputTokens),
                subtitle: "API \(formatMixedCost(cost.outputUSD, isCodexSelected: store.selectedGroup == .codex))",
                accent: TelemetryTheme.textPrimary
            )
        }
    }

    private func costKPICard(cost: CostBreakdown, split: (codexUSD: Double, nonCodexUSD: Double)) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("API EQUIV COST · \(store.selectedTimeRange.label)")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(TelemetryTheme.textMuted)
                .lineLimit(1)

            if store.currencyMode == .splitNative && store.selectedGroup == .all {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(TelemetryFormat.currency(split.nonCodexUSD, code: .hkd, hkdPerUSD: store.hkdPerUSD))
                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                        .foregroundStyle(TelemetryTheme.neonEmerald)
                    Text("+ \(TelemetryFormat.currency(split.codexUSD, code: .usd, hkdPerUSD: store.hkdPerUSD))")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(TelemetryTheme.neonAmber)
                }
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)

                Text("Cache savings: \(TelemetryFormat.currency(cost.cacheSavingsUSD, code: .hkd, hkdPerUSD: store.hkdPerUSD))")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else {
                let providerHint: AgentProvider? = store.selectedGroup == .codex ? .codex : .antigravityGemini
                let code = store.currencyFor(provider: providerHint)
                Text(TelemetryFormat.currency(cost.totalUSD, code: code, hkdPerUSD: store.hkdPerUSD))
                    .font(.system(size: 22, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(store.selectedGroup == .codex ? TelemetryTheme.neonAmber : TelemetryTheme.neonEmerald)
                    .lineLimit(1)

                Text("Cache savings: \(TelemetryFormat.currency(cost.cacheSavingsUSD, code: code, hkdPerUSD: store.hkdPerUSD))")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .telemetryCard(cornerRadius: 10)
    }

    private func formatMixedCost(_ usd: Double, isCodexSelected: Bool) -> String {
        let code = store.currencyFor(provider: isCodexSelected ? .codex : .antigravityGemini)
        return TelemetryFormat.currency(usd, code: code, hkdPerUSD: store.hkdPerUSD)
    }

    private func kpiCard(title: String, value: String, subtitle: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(TelemetryTheme.textMuted)
                .lineLimit(1)

            Text(value)
                .font(.system(size: 22, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(accent)
                .lineLimit(1)

            Text(subtitle)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(TelemetryTheme.textSecondary)
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .telemetryCard(cornerRadius: 10)
    }
}

// MARK: - Platform API Equivalent Cost Comparison Bar

struct PlatformCostComparisonView: View {
    @Bindable var store: TelemetryStore
    var onOpenRates: () -> Void

    var body: some View {
        let summaries = store.platformSummaries

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("API COST ESTIMATES BY PLATFORM (\(store.selectedTimeRange.label))")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textSecondary)

                Spacer()

                Text("1 USD = \(String(format: "%.2f", store.hkdPerUSD)) HKD")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textMuted)

                Button("Rate Table →", action: onOpenRates)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(TelemetryTheme.neonMagenta)
                    .buttonStyle(.plain)
            }

            if summaries.isEmpty {
                Text("No platform usage in this time range.")
                    .font(.system(size: 11))
                    .foregroundStyle(TelemetryTheme.textMuted)
                    .padding(.vertical, 8)
            } else {
                // Segmented bar
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        ForEach(summaries) { item in
                            let w = max(6, geo.size.width * (item.sharePercent / 100.0))
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(item.provider.accentColor)
                                .frame(width: w)
                        }
                    }
                }
                .frame(height: 8)

                // Cards
                HStack(spacing: 10) {
                    ForEach(summaries) { item in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Circle()
                                    .fill(item.provider.accentColor)
                                    .frame(width: 7, height: 7)
                                Text(item.provider.displayName)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(TelemetryTheme.textPrimary)
                                    .lineLimit(1)
                                Spacer()
                                Text(String(format: "%.1f%%", item.sharePercent))
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(TelemetryTheme.textSecondary)
                            }

                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(store.formatCost(item.costUSD, for: item.provider))
                                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                                    .foregroundStyle(item.provider.accentColor)

                                let secondaryCode: CurrencyCode = store.currencyFor(provider: item.provider) == .usd ? .hkd : .usd
                                Text(TelemetryFormat.currency(item.costUSD, code: secondaryCode, hkdPerUSD: store.hkdPerUSD))
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(TelemetryTheme.textMuted)
                            }
                            .monospacedDigit()

                            Text("\(TelemetryFormat.tokens(item.totalTokens)) · \(item.calls) CALLS · Saved \(store.formatCost(item.savingsUSD, for: item.provider))")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(TelemetryTheme.textMuted)
                                .lineLimit(1)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .telemetryCard(cornerRadius: 9, fillColor: TelemetryTheme.bgElevated.opacity(0.65))
                    }
                }
            }
        }
        .padding(14)
        .telemetryCard(cornerRadius: 12)
    }
}

// MARK: - Model Distribution

struct ModelDistributionCard: View {
    @Bindable var store: TelemetryStore

    var body: some View {
        let rows = store.modelDistribution

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("MODEL DISTRIBUTION")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textSecondary)

                Spacer()

                HStack(spacing: 4) {
                    modeButton("BY COST", active: store.sortDistributionByCost) {
                        store.sortDistributionByCost = true
                    }
                    modeButton("BY TOKENS", active: !store.sortDistributionByCost) {
                        store.sortDistributionByCost = false
                    }
                }
            }

            if rows.isEmpty {
                Text("No model usage yet.")
                    .font(.system(size: 11))
                    .foregroundStyle(TelemetryTheme.textMuted)
                    .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                VStack(spacing: 10) {
                    ForEach(rows.prefix(8)) { row in
                        distributionRow(row)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .telemetryCard(cornerRadius: 12)
    }

    private func modeButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .foregroundStyle(active ? TelemetryTheme.textPrimary : TelemetryTheme.textMuted)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(active ? TelemetryTheme.bgElevated : Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(active ? TelemetryTheme.borderStrong : TelemetryTheme.borderSubtle, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .buttonStyle(.plain)
    }

    private func distributionRow(_ row: ModelDistributionRow) -> some View {
        let share = store.sortDistributionByCost ? row.shareByCost : row.shareByTokens

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Circle()
                    .fill(row.provider.accentColor)
                    .frame(width: 7, height: 7)

                Text(row.model)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TelemetryTheme.textPrimary)
                    .lineLimit(1)

                TelemetryBadge(text: row.provider.group.label, color: row.provider.accentColor)

                Text(row.priceRate.compactPriceTag)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textMuted)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(TelemetryTheme.bgVoid)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                Spacer()

                VStack(alignment: .trailing, spacing: 1) {
                    Text(store.formatCost(row.cost.totalUSD, for: row.provider))
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(row.provider.accentColor)
                    Text("\(TelemetryFormat.tokens(row.totalTokens)) · \(String(format: "%.1f%%", share))")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(TelemetryTheme.textMuted)
                }
                .monospacedDigit()
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(TelemetryTheme.bgVoid)
                    Capsule()
                        .fill(row.provider.accentColor)
                        .frame(width: max(4, geo.size.width * min(1.0, share / 100.0)))
                }
            }
            .frame(height: 5)

            HStack {
                Text("CALLS \(row.calls)  IN \(TelemetryFormat.tokens(row.freshInputTokens))  CACHE \(TelemetryFormat.tokens(row.cachedInputTokens))  OUT \(TelemetryFormat.tokens(row.outputTokens))")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textMuted)
                Spacer()
                Text("Saved \(store.formatCost(row.cost.cacheSavingsUSD, for: row.provider))")
                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.neonEmerald)
            }
        }
        .padding(9)
        .telemetryCard(cornerRadius: 8, fillColor: TelemetryTheme.bgElevated.opacity(0.45))
    }
}

// MARK: - Usage Spectrum + Top Sessions

struct UsageSpectrumAndSessionsCard: View {
    @Bindable var store: TelemetryStore

    var body: some View {
        let buckets = store.hourlySpectrum
        let maxTokens = max(1, buckets.map(\.totalTokens).max() ?? 1)
        let sessions = store.topSessions

        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("USAGE SPECTRUM")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textSecondary)
                Spacer()
                Text(store.selectedTimeRange.label)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textMuted)
            }

            // Hourly bar chart
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(buckets) { bucket in
                    let ratio = Double(bucket.totalTokens) / Double(maxTokens)
                    VStack(spacing: 4) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [TelemetryTheme.neonEmerald, TelemetryTheme.neonCyan],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(height: bucket.totalTokens > 0 ? max(6, CGFloat(ratio) * 90) : 2)
                            .opacity(bucket.totalTokens > 0 ? 1.0 : 0.25)

                        Text(bucket.label)
                            .font(.system(size: 8.5, design: .monospaced))
                            .foregroundStyle(TelemetryTheme.textMuted)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .help("\(bucket.label): \(TelemetryFormat.tokens(bucket.totalTokens)) tokens (\(bucket.calls) calls)")
                }
            }
            .frame(height: 115)

            Divider().overlay(TelemetryTheme.borderSubtle)

            HStack {
                Text("TOP SESSIONS")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textSecondary)
                Spacer()
                Text("BY API COST")
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(TelemetryTheme.textMuted)
            }

            if sessions.isEmpty {
                Text("No session history yet.")
                    .font(.system(size: 11))
                    .foregroundStyle(TelemetryTheme.textMuted)
                    .padding(.vertical, 12)
            } else {
                VStack(spacing: 6) {
                    ForEach(sessions.prefix(5)) { s in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(s.provider.accentColor)
                                .frame(width: 6, height: 6)
                            Text(s.title)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(TelemetryTheme.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text(TelemetryFormat.tokens(s.totalTokens))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(TelemetryTheme.textMuted)
                            Text(store.formatCost(s.costUSD, for: s.provider))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(s.provider.accentColor)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .telemetryCard(cornerRadius: 7, fillColor: TelemetryTheme.bgElevated.opacity(0.45))
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .telemetryCard(cornerRadius: 12)
    }
}
