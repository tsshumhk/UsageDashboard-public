import AppKit
import Foundation
import Observation

@MainActor
@Observable
final class TelemetryStore {
    // MARK: - User Preferences & Filters
    var selectedGroup: AgentGroup = .all
    var selectedProviderForBanner: AgentProvider = .antigravityGemini
    var selectedTimeRange: TimeRangeFilter = .twentyFourHours
    private(set) var displayCurrency: CurrencyCode = .usd
    private(set) var currencyQuotes: [CurrencyCode: CurrencyQuote] = [:]
    private(set) var currencyLoading = false
    private(set) var currencyRefreshFailed = false
    @ObservationIgnored private var currencyTask: Task<Void, Never>?
    @ObservationIgnored private var currencyRequest = UUID()

    var autoRefreshEnabled: Bool = true {
        didSet {
            persistSettings()
            restartAutoRefreshTimer()
        }
    }
    var isFloatingPillVisible: Bool = true {
        didSet {
            guard isFloatingPillVisible != oldValue else { return }
            defaults.set(isFloatingPillVisible, forKey: Keys.floatingPill)
            onPillVisibilityChanged?(isFloatingPillVisible)
        }
    }
    var onPillVisibilityChanged: ((Bool) -> Void)?
    var onTelemetryUpdated: (() -> Void)?
    var sortDistributionByCost: Bool = true
    var hubGridMode: Bool = true
    var isSamplePreviewActive: Bool = false

    // MARK: - Custom Log Directories
    var antigravityPath: String
    var codexPath: String
    var geminiCLIPath: String

    // MARK: - Calibration & Pricing
    var quotaConfigs: [AgentProvider: AgentQuotaConfig] = [:] {
        didSet {
            persistSettings()
            onTelemetryUpdated?()
        }
    }
    var priceRates: [ModelPriceRate] = ModelPriceRate.defaults {
        didSet { persistSettings() }
    }

    // MARK: - Live Telemetry Data
    private(set) var events: [UsageEvent] = []
    private(set) var diagnostics: [LogSourceDiagnostic] = []
    private(set) var lastUpdated: Date = Date()
    private(set) var isRefreshing: Bool = false

    private(set) var isCheckingAntigravityQuota = false
    private(set) var antigravityQuotaNotice: String?
    private var officialAntigravity = AntigravityOfficialQuotas()
    private var liveCodex = ProviderQuotaReadings()
    @ObservationIgnored private var codexQuotaRequestInFlight = false
    @ObservationIgnored private var nextCodexQuotaCheck = Date.distantPast

    private var isDefaultCodexPath: Bool {
        URL(fileURLWithPath: codexPath).standardizedFileURL.path ==
            CodexLogParser.defaultDirectory().standardizedFileURL.path
    }

    private func checkCodexQuota(now: Date = Date()) {
        guard !isSamplePreviewActive, isDefaultCodexPath, !codexQuotaRequestInFlight,
              now >= nextCodexQuotaCheck else { return }
        codexQuotaRequestInFlight = true
        nextCodexQuotaCheck = now.addingTimeInterval(codexQuotaPollInterval)
        let fetch = codexQuotaFetch
        Task.detached(priority: .utility) { [weak self] in
            let readings = fetch()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.codexQuotaRequestInFlight = false
                guard !self.isSamplePreviewActive, self.isDefaultCodexPath else { return }
                if let readings { self.liveCodex = readings }
                self.onTelemetryUpdated?()
            }
        }
    }

    func providerQuotaReadings(for provider: AgentProvider) -> ProviderQuotaReadings {
        guard !isSamplePreviewActive else { return ProviderQuotaReadings() }
        switch provider {
            case .antigravityGemini: return officialAntigravity.gemini
            case .antigravityClaude: return officialAntigravity.thirdParty
            case .codex: return isDefaultCodexPath ? liveCodex : ProviderQuotaReadings()
            case .geminiCLI: return ProviderQuotaReadings()
        }
    }

    func checkAntigravityQuota() {
        guard !isSamplePreviewActive, !isCheckingAntigravityQuota else { return }
        isCheckingAntigravityQuota = true
        antigravityQuotaNotice = nil
        Task.detached(priority: .utility) {
            let result = AntigravityQuotaCheck.fetch()
            await MainActor.run {
                self.isCheckingAntigravityQuota = false
                switch result {
                    case .success(let readings):
                        self.officialAntigravity = readings
                    case .cliMissing:
                        self.officialAntigravity = AntigravityOfficialQuotas()
                        self.antigravityQuotaNotice = "Install and sign in to the official agy CLI first."
                    case .unavailable:
                        self.officialAntigravity = AntigravityOfficialQuotas()
                        self.antigravityQuotaNotice = "Could not read quota. Check agy sign-in and version."
                }
            }
        }
    }

    // MARK: - Unread Activity Tracking
    var readSessionTimestamps: [String: Date] = [:] {
        didSet { persistReadState() }
    }

    private var refreshTimer: Timer?
    private let defaults: UserDefaults
    private let codexQuotaFetch: @Sendable () -> ProviderQuotaReadings?
    private let codexQuotaPollInterval: TimeInterval
    private let refreshInterval: TimeInterval

    private enum Keys {
        static let currencyMode = "telemetry.currencyMode"
        static let currencyQuotes = "telemetry.currencyQuotes"
        static let autoRefresh = "telemetry.autoRefresh"
        static let floatingPill = "telemetry.floatingPill"
        static let quotaConfigs = "telemetry.quotaConfigs"
        static let priceRates = "telemetry.priceRates"
        static let antigravityPath = "telemetry.path.antigravity"
        static let codexPath = "telemetry.path.codex"
        static let geminiCLIPath = "telemetry.path.geminiCLI"
        static let readSessions = "telemetry.readSessions"
    }

    init(
        defaults: UserDefaults = .standard,
        startRefreshing: Bool = true,
        codexQuotaFetch: @escaping @Sendable () -> ProviderQuotaReadings? = { CodexQuotaCheck.fetch() },
        codexQuotaPollInterval: TimeInterval = 120,
        refreshInterval: TimeInterval = 15
    ) {
        self.defaults = defaults
        self.codexQuotaFetch = codexQuotaFetch
        self.codexQuotaPollInterval = codexQuotaPollInterval
        self.refreshInterval = refreshInterval
        self.isFloatingPillVisible = defaults.object(forKey: Keys.floatingPill) as? Bool ?? true
        self.antigravityPath = defaults.string(forKey: Keys.antigravityPath)
            ?? AntigravityLogParser.defaultDirectory().path
        self.codexPath = defaults.string(forKey: Keys.codexPath)
            ?? CodexLogParser.defaultDirectory().path
        self.geminiCLIPath = defaults.string(forKey: Keys.geminiCLIPath)
            ?? GeminiCLILogParser.defaultDirectory().path

        loadSettings()
        if startRefreshing {
            refreshNow()
            restartAutoRefreshTimer()
            refreshDisplayCurrency()
        }
    }

    // MARK: - Refresh & Parsing

    func refreshNow() {
        checkCodexQuota()
        guard !isRefreshing else { return }
        isRefreshing = true

        if isSamplePreviewActive {
            self.events = SampleTelemetryGenerator.makeSampleEvents()
            self.diagnostics = [
                LogSourceDiagnostic(
                    id: "sample",
                    name: "Sample Preview Mode",
                    path: "In-Memory Demo Dataset",
                    exists: true,
                    readable: true,
                    filesScanned: 1,
                    eventsParsed: self.events.count,
                    note: "Demo preview active — disable in DIAG to return to live local logs"
                )
            ]
            self.lastUpdated = Date()
            self.isRefreshing = false
            self.onTelemetryUpdated?()
            return
        }

        let agDir = URL(fileURLWithPath: antigravityPath, isDirectory: true)
        let cxDir = URL(fileURLWithPath: codexPath, isDirectory: true)
        let gcDir = URL(fileURLWithPath: geminiCLIPath, isDirectory: true)

        Task.detached(priority: .userInitiated) {
            let ag = AntigravityLogParser.parse(directory: agDir)
            let cx = CodexLogParser.parse(directory: cxDir)
            let gc = GeminiCLILogParser.parse(directory: gcDir)

            let combined = (ag.events + cx.events + gc.events)
                .sorted { $0.timestamp > $1.timestamp }
            let diags = [ag.diagnostic, cx.diagnostic, gc.diagnostic]

            await MainActor.run {
                self.events = combined
                self.diagnostics = diags
                self.lastUpdated = Date()
                self.isRefreshing = false
                self.onTelemetryUpdated?()
            }
        }
    }

    func toggleSamplePreview(_ enabled: Bool) {
        isSamplePreviewActive = enabled
        refreshNow()
    }

    func pickDirectory(for source: AgentGroup) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.prompt = "Grant Access"
        panel.message = "Select the log directory for \(source.label)"

        if panel.runModal() == .OK, let url = panel.url {
            switch source {
            case .antigravity, .all:
                antigravityPath = url.path
                defaults.set(url.path, forKey: Keys.antigravityPath)
            case .codex:
                codexPath = url.path
                defaults.set(url.path, forKey: Keys.codexPath)
            case .geminiCLI:
                geminiCLIPath = url.path
                defaults.set(url.path, forKey: Keys.geminiCLIPath)
            }
            refreshNow()
        }
    }

    func resetDirectoryPaths() {
        antigravityPath = AntigravityLogParser.defaultDirectory().path
        codexPath = CodexLogParser.defaultDirectory().path
        geminiCLIPath = GeminiCLILogParser.defaultDirectory().path
        defaults.removeObject(forKey: Keys.antigravityPath)
        defaults.removeObject(forKey: Keys.codexPath)
        defaults.removeObject(forKey: Keys.geminiCLIPath)
        refreshNow()
    }

    // MARK: - Selection Helpers

    func selectProviderCard(_ provider: AgentProvider) {
        selectedProviderForBanner = provider
        switch provider {
        case .antigravityGemini, .antigravityClaude:
            selectedGroup = .antigravity
        case .codex:
            selectedGroup = .codex
        case .geminiCLI:
            selectedGroup = .geminiCLI
        }
    }

    func selectGroup(_ group: AgentGroup) {
        selectedGroup = group
        switch group {
        case .all, .antigravity:
            if selectedProviderForBanner.group != .antigravity && group == .antigravity {
                selectedProviderForBanner = .antigravityGemini
            }
        case .codex:
            selectedProviderForBanner = .codex
        case .geminiCLI:
            selectedProviderForBanner = .geminiCLI
        }
    }

    // MARK: - Filtered Events & KPIs

    var filteredEvents: [UsageEvent] {
        let now = Date()
        return events.filter { event in
            guard selectedGroup.matches(event.provider) else { return false }
            if let duration = selectedTimeRange.durationSeconds {
                return event.timestamp >= now.addingTimeInterval(-duration)
            }
            return true
        }
    }

    func events(for provider: AgentProvider, in range: TimeRangeFilter) -> [UsageEvent] {
        let now = Date()
        return events.filter { event in
            guard event.provider == provider else { return false }
            if let duration = range.durationSeconds {
                return event.timestamp >= now.addingTimeInterval(-duration)
            }
            return true
        }
    }

    func quotaSnapshot(for provider: AgentProvider) -> QuotaWindowSnapshot {
        let now = Date()
        let config = quotaConfigs[provider] ?? AgentQuotaConfig.defaultConfig(for: provider)
        let cutoff5h = now.addingTimeInterval(-5 * 3600)
        let cutoff7d = now.addingTimeInterval(-7 * 24 * 3600)

        var used5h = 0
        var calls5h = 0
        var earliest5h: Date?

        var used7d = 0
        var calls7d = 0
        var earliest7d: Date?

        for event in events where event.provider == provider {
            let tokens = config.includeCachedInQuota
                ? event.totalTokens
                : (event.freshInputTokens + event.outputTokens + event.toolTokens)

            if event.timestamp >= cutoff7d {
                used7d += tokens
                calls7d += 1
                if earliest7d == nil || event.timestamp < earliest7d! {
                    earliest7d = event.timestamp
                }
            }
            if event.timestamp >= cutoff5h {
                used5h += tokens
                calls5h += 1
                if earliest5h == nil || event.timestamp < earliest5h! {
                    earliest5h = event.timestamp
                }
            }
        }

        let live = provider == .codex ? providerQuotaReadings(for: provider) : ProviderQuotaReadings()
        return QuotaWindowSnapshot(
            provider: provider,
            used5hTokens: used5h,
            limit5hTokens: config.fiveHourTokenLimit,
            calls5h: calls5h,
            earliest5hEvent: earliest5h,
            used7dTokens: used7d,
            limit7dTokens: config.weeklyTokenLimit,
            calls7d: calls7d,
            earliest7dEvent: earliest7d,
            official5h: live.fiveHour.flatMap { $0.isCurrent(at: now, maxAge: CodexQuotaCheck.maxAge) ? $0 : nil },
            official7d: live.sevenDay.flatMap { $0.isCurrent(at: now, maxAge: CodexQuotaCheck.maxAge) ? $0 : nil }
        )
    }

    // MARK: - Pricing & Cost Calculations

    func priceRate(for model: String, provider: AgentProvider) -> ModelPriceRate {
        let lower = model.lowercased()
        if let matched = priceRates.first(where: { lower.contains($0.pattern.lowercased()) }) {
            return matched
        }
        switch provider {
        case .antigravityGemini:
            return priceRates.first(where: { $0.pattern == "gemini 4 hydrogen" }) ?? ModelPriceRate.defaults[1]
        case .antigravityClaude:
            return priceRates.first(where: { $0.pattern == "claude opus" }) ?? ModelPriceRate.defaults[6]
        case .codex:
            return priceRates.first(where: { $0.pattern == "gpt-5.3-codex" }) ?? ModelPriceRate.defaults[8]
        case .geminiCLI:
            return priceRates.first(where: { $0.pattern == "gemini-2.5-pro" }) ?? ModelPriceRate.defaults[2]
        }
    }

    func costBreakdown(for event: UsageEvent) -> CostBreakdown {
        let rate = priceRate(for: event.model, provider: event.provider)
        let freshUSD = (Double(event.freshInputTokens) / 1_000_000.0) * rate.inputPerMillionUSD
        let cachedUSD = (Double(event.cachedInputTokens) / 1_000_000.0) * rate.cachedPerMillionUSD
        let outputUSD = (Double(event.outputTokens) / 1_000_000.0) * rate.outputPerMillionUSD
        let fullInputCostOfCached = (Double(event.cachedInputTokens) / 1_000_000.0) * rate.inputPerMillionUSD
        let savingsUSD = max(0, fullInputCostOfCached - cachedUSD)
        return CostBreakdown(
            freshInputUSD: freshUSD,
            cachedReadUSD: cachedUSD,
            outputUSD: outputUSD,
            cacheSavingsUSD: savingsUSD
        )
    }

    private var activeCurrencyQuote: CurrencyQuote? {
        currencyQuotes[displayCurrency].flatMap { $0.isUsable(for: displayCurrency) ? $0 : nil }
    }

    var currencyStatus: String {
        if displayCurrency == .usd { return "App estimates in USD" }
        if currencyLoading { return "Checking rate… showing cached rate or USD" }
        if let quote = activeCurrencyQuote {
            return "1 USD = \(quote.rate.formatted(.number.precision(.fractionLength(0...5)))) \(displayCurrency.rawValue) · \(quote.date)" +
                (currencyRefreshFailed ? " · Cached" : "")
        }
        return "\(displayCurrency.rawValue) rate unavailable · showing USD"
    }

    var effectiveCurrency: CurrencyCode {
        activeCurrencyQuote?.quote ?? .usd
    }

    func formatCost(_ usd: Double, for _: AgentProvider? = nil) -> String {
        let quote = activeCurrencyQuote
        return TelemetryFormat.currency(usd, code: quote?.quote ?? .usd, unitsPerUSD: quote?.rate ?? 1)
    }

    func selectCurrency(_ code: CurrencyCode) {
        displayCurrency = code
        defaults.set(code.rawValue, forKey: Keys.currencyMode)
        refreshDisplayCurrency()
    }

    func refreshDisplayCurrency() {
        currencyTask?.cancel()
        currencyRequest = UUID()
        let request = currencyRequest
        let code = displayCurrency
        currencyRefreshFailed = false
        currencyLoading = code != .usd
        guard code != .usd else { return }
        currencyTask = Task { [weak self] in
            do {
                let quote = try await CurrencyQuotes.fetch(code)
                guard let self, self.currencyRequest == request else { return }
                self.currencyQuotes[code] = quote
                if let data = try? JSONEncoder().encode(self.currencyQuotes) {
                    self.defaults.set(data, forKey: Keys.currencyQuotes)
                }
                self.currencyLoading = false
            } catch {
                guard let self, self.currencyRequest == request else { return }
                self.currencyRefreshFailed = true
                self.currencyLoading = false
            }
        }
    }

    // MARK: - Aggregated Metrics (Filtered)

    var filteredFreshInputTokens: Int {
        filteredEvents.reduce(0) { $0 + $1.freshInputTokens }
    }

    var filteredCachedTokens: Int {
        filteredEvents.reduce(0) { $0 + $1.cachedInputTokens }
    }

    var filteredOutputTokens: Int {
        filteredEvents.reduce(0) { $0 + $1.outputTokens }
    }

    var filteredTotalTokens: Int {
        filteredEvents.reduce(0) { $0 + $1.totalTokens }
    }

    var filteredCacheHitRate: Double {
        let denom = filteredFreshInputTokens + filteredCachedTokens
        guard denom > 0 else { return 0 }
        return (Double(filteredCachedTokens) / Double(denom)) * 100.0
    }

    var filteredSessionCount: Int {
        Set(filteredEvents.map { "\($0.provider.rawValue):\($0.sessionId)" }).count
    }

    var filteredCostAggregate: CostBreakdown {
        var fresh = 0.0
        var cached = 0.0
        var output = 0.0
        var savings = 0.0
        for ev in filteredEvents {
            let b = costBreakdown(for: ev)
            fresh += b.freshInputUSD
            cached += b.cachedReadUSD
            output += b.outputUSD
            savings += b.cacheSavingsUSD
        }
        return CostBreakdown(freshInputUSD: fresh, cachedReadUSD: cached, outputUSD: output, cacheSavingsUSD: savings)
    }

    var platformSummaries: [PlatformCostSummary] {
        let activeEvents = filteredEvents
        let totalUSD = activeEvents.reduce(0.0) { $0 + costBreakdown(for: $1).totalUSD }

        return AgentProvider.allCases.compactMap { provider in
            let evs = activeEvents.filter { $0.provider == provider }
            guard !evs.isEmpty else { return nil }
            let cost = evs.reduce(0.0) { $0 + costBreakdown(for: $1).totalUSD }
            let savings = evs.reduce(0.0) { $0 + costBreakdown(for: $1).cacheSavingsUSD }
            let tokens = evs.reduce(0) { $0 + $1.totalTokens }
            let share = totalUSD > 0 ? (cost / totalUSD) * 100.0 : 0.0
            return PlatformCostSummary(
                provider: provider,
                calls: evs.count,
                totalTokens: tokens,
                costUSD: cost,
                savingsUSD: savings,
                sharePercent: share
            )
        }
        .sorted { $0.costUSD > $1.costUSD }
    }

    var modelDistribution: [ModelDistributionRow] {
        struct Acc {
            let model: String
            let provider: AgentProvider
            var calls = 0
            var fresh = 0
            var cached = 0
            var output = 0
            var total = 0
            var freshUSD = 0.0
            var cachedUSD = 0.0
            var outUSD = 0.0
            var savingsUSD = 0.0
        }

        var map: [String: Acc] = [:]
        for ev in filteredEvents {
            let key = "\(ev.provider.rawValue)::\(ev.model)"
            var acc = map[key] ?? Acc(model: ev.model, provider: ev.provider)
            let b = costBreakdown(for: ev)
            acc.calls += 1
            acc.fresh += ev.freshInputTokens
            acc.cached += ev.cachedInputTokens
            acc.output += ev.outputTokens
            acc.total += ev.totalTokens
            acc.freshUSD += b.freshInputUSD
            acc.cachedUSD += b.cachedReadUSD
            acc.outUSD += b.outputUSD
            acc.savingsUSD += b.cacheSavingsUSD
            map[key] = acc
        }

        let grandCost = map.values.reduce(0.0) { $0 + $1.freshUSD + $1.cachedUSD + $1.outUSD }
        let grandTokens = map.values.reduce(0) { $0 + $1.total }

        let rows = map.values.map { acc -> ModelDistributionRow in
            let cost = CostBreakdown(
                freshInputUSD: acc.freshUSD,
                cachedReadUSD: acc.cachedUSD,
                outputUSD: acc.outUSD,
                cacheSavingsUSD: acc.savingsUSD
            )
            let shareCost = grandCost > 0 ? (cost.totalUSD / grandCost) * 100.0 : 0.0
            let shareTokens = grandTokens > 0 ? (Double(acc.total) / Double(grandTokens)) * 100.0 : 0.0
            return ModelDistributionRow(
                model: acc.model,
                provider: acc.provider,
                calls: acc.calls,
                freshInputTokens: acc.fresh,
                cachedInputTokens: acc.cached,
                outputTokens: acc.output,
                totalTokens: acc.total,
                cost: cost,
                priceRate: priceRate(for: acc.model, provider: acc.provider),
                shareByCost: shareCost,
                shareByTokens: shareTokens
            )
        }

        return rows.sorted {
            if sortDistributionByCost {
                return $0.cost.totalUSD > $1.cost.totalUSD
            }
            return $0.totalTokens > $1.totalTokens
        }
    }

    var hourlySpectrum: [HourlySpectrumBucket] {
        let cal = Calendar.current
        let now = Date()
        let currentHour = cal.dateInterval(of: .hour, for: now)?.start ?? now

        let bucketCount: Int
        switch selectedTimeRange {
        case .fiveHours: bucketCount = 6
        case .twentyFourHours: bucketCount = 16
        case .sevenDays, .thirtyDays, .all: bucketCount = 16
        }

        let stepHours: Int
        switch selectedTimeRange {
        case .fiveHours, .twentyFourHours: stepHours = 1
        case .sevenDays: stepHours = 12
        case .thirtyDays, .all: stepHours = 48
        }

        let hourFmt = DateFormatter()
        hourFmt.dateFormat = stepHours >= 12 ? "MM/dd" : "HH'H'"

        var buckets: [HourlySpectrumBucket] = []
        for idx in stride(from: bucketCount - 1, through: 0, by: -1) {
            let end = cal.date(byAdding: .hour, value: -(idx * stepHours) + stepHours, to: currentHour) ?? now
            let start = cal.date(byAdding: .hour, value: -stepHours, to: end) ?? now

            let slice = filteredEvents.filter { $0.timestamp >= start && $0.timestamp < end }
            let tokens = slice.reduce(0) { $0 + $1.totalTokens }
            let cost = slice.reduce(0.0) { $0 + costBreakdown(for: $1).totalUSD }

            buckets.append(HourlySpectrumBucket(
                hourStart: start,
                label: hourFmt.string(from: start),
                totalTokens: tokens,
                totalCostUSD: cost,
                calls: slice.count
            ))
        }
        return buckets
    }

    var activityFeed: [SessionActivityItem] {
        buildSessionList(from: events, limit: 12)
    }

    var topSessions: [SessionActivityItem] {
        buildSessionList(from: filteredEvents, limit: 8)
            .sorted { $0.costUSD > $1.costUSD }
    }

    var unreadCount: Int {
        activityFeed.filter(\.isUnread).count
    }

    func markAllRead() {
        var updated = readSessionTimestamps
        for item in activityFeed {
            updated[item.id] = item.lastActiveAt
        }
        readSessionTimestamps = updated
    }

    func markRead(sessionId: String, at date: Date) {
        var updated = readSessionTimestamps
        updated[sessionId] = date
        readSessionTimestamps = updated
    }

    private func buildSessionList(from source: [UsageEvent], limit: Int) -> [SessionActivityItem] {
        struct Acc {
            let id: String
            let provider: AgentProvider
            var title: String
            var lastActive: Date
            var calls = 0
            var tokens = 0
            var costUSD = 0.0
        }

        var map: [String: Acc] = [:]
        for ev in source {
            let key = "\(ev.provider.rawValue):\(ev.sessionId)"
            var acc = map[key] ?? Acc(
                id: key,
                provider: ev.provider,
                title: ev.sessionTitle,
                lastActive: ev.timestamp
            )
            if ev.timestamp > acc.lastActive {
                acc.lastActive = ev.timestamp
            }
            acc.calls += 1
            acc.tokens += ev.totalTokens
            acc.costUSD += costBreakdown(for: ev).totalUSD
            map[key] = acc
        }

        return map.values
            .sorted { $0.lastActive > $1.lastActive }
            .prefix(limit)
            .map { acc in
                let lastRead = readSessionTimestamps[acc.id]
                let isUnread = lastRead == nil || acc.lastActive > lastRead!
                return SessionActivityItem(
                    id: acc.id,
                    provider: acc.provider,
                    title: acc.title,
                    lastActiveAt: acc.lastActive,
                    calls: acc.calls,
                    totalTokens: acc.tokens,
                    costUSD: acc.costUSD,
                    isUnread: isUnread
                )
            }
    }

    // MARK: - 24h Summary for Menu Bar Footer

    var summary24hTokens: Int {
        let cutoff = Date().addingTimeInterval(-24 * 3600)
        return events.filter { $0.timestamp >= cutoff }.reduce(0) { $0 + $1.totalTokens }
    }

    var summary24hCostUSD: Double {
        let cutoff = Date().addingTimeInterval(-24 * 3600)
        return events.lazy.filter { $0.timestamp >= cutoff }
            .reduce(0) { $0 + costBreakdown(for: $1).totalUSD }
    }

    // MARK: - Persistence

    private func restartAutoRefreshTimer() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        guard autoRefreshEnabled else { return }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshNow()
            }
        }
    }

    private func persistSettings() {
        defaults.set(autoRefreshEnabled, forKey: Keys.autoRefresh)

        if let data = try? JSONEncoder().encode(quotaConfigs) {
            defaults.set(data, forKey: Keys.quotaConfigs)
        }
        if let data = try? JSONEncoder().encode(priceRates) {
            defaults.set(data, forKey: Keys.priceRates)
        }
    }

    private func persistReadState() {
        if let data = try? JSONEncoder().encode(readSessionTimestamps) {
            defaults.set(data, forKey: Keys.readSessions)
        }
    }

    private func loadSettings() {
        displayCurrency = CurrencyCode.saved(defaults.string(forKey: Keys.currencyMode))
        if let data = defaults.data(forKey: Keys.currencyQuotes),
           let quotes = try? JSONDecoder().decode([CurrencyCode: CurrencyQuote].self, from: data) {
            currencyQuotes = quotes
        }

        if defaults.object(forKey: Keys.autoRefresh) != nil {
            autoRefreshEnabled = defaults.bool(forKey: Keys.autoRefresh)
        }
        if let data = defaults.data(forKey: Keys.quotaConfigs),
           let decoded = try? JSONDecoder().decode([AgentProvider: AgentQuotaConfig].self, from: data) {
            quotaConfigs = decoded
        } else {
            var initial: [AgentProvider: AgentQuotaConfig] = [:]
            for p in AgentProvider.allCases {
                initial[p] = AgentQuotaConfig.defaultConfig(for: p)
            }
            quotaConfigs = initial
        }

        if let data = defaults.data(forKey: Keys.priceRates),
           let decoded = try? JSONDecoder().decode([ModelPriceRate].self, from: data),
           !decoded.isEmpty {
            priceRates = decoded
        }

        if let data = defaults.data(forKey: Keys.readSessions),
           let decoded = try? JSONDecoder().decode([String: Date].self, from: data) {
            readSessionTimestamps = decoded
        }
    }
}
