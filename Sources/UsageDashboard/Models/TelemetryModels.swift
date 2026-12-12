import Foundation
import SwiftUI

// MARK: - Agents & Groups

enum AgentProvider: String, CaseIterable, Codable, Identifiable, Sendable {
    case antigravityGemini = "ag_gemini"
    case antigravityClaude = "ag_claude"
    case codex = "codex"
    case geminiCLI = "gemini_cli"

    var id: String { rawValue }

    var indexBadge: String {
        switch self {
        case .antigravityGemini: return "01"
        case .antigravityClaude: return "02"
        case .codex: return "03"
        case .geminiCLI: return "04"
        }
    }

    var cardCode: String {
        switch self {
        case .antigravityGemini: return "AG·GEM"
        case .antigravityClaude: return "AG·CLD"
        case .codex: return "CODEX"
        case .geminiCLI: return "G·CLI"
        }
    }

    var pillAbbrev: String {
        switch self {
        case .antigravityGemini: return "G"
        case .antigravityClaude: return "C"
        case .codex: return "X"
        case .geminiCLI: return "GC"
        }
    }

    var displayName: String {
        switch self {
        case .antigravityGemini: return "Antigravity · Gemini"
        case .antigravityClaude: return "Antigravity · Claude/GPT"
        case .codex: return "OpenAI Codex"
        case .geminiCLI: return "Gemini CLI"
        }
    }

    var bannerTitle: String {
        switch self {
        case .antigravityGemini: return "AG · GEMINI"
        case .antigravityClaude: return "AG · CLAUDE / GPT"
        case .codex: return "OPENAI · CODEX"
        case .geminiCLI: return "GEMINI · CLI"
        }
    }

    var group: AgentGroup {
        switch self {
        case .antigravityGemini, .antigravityClaude: return .antigravity
        case .codex: return .codex
        case .geminiCLI: return .geminiCLI
        }
    }

    var accentHex: UInt {
        switch self {
        case .antigravityGemini: return 0x22F3A8
        case .antigravityClaude: return 0x38BDF8
        case .codex: return 0xF59E0B
        case .geminiCLI: return 0xA855F7
        }
    }

    var accentColor: Color { Color(hex: accentHex) }
}

enum AgentGroup: String, CaseIterable, Codable, Identifiable, Sendable {
    case all = "all"
    case antigravity = "antigravity"
    case codex = "codex"
    case geminiCLI = "gemini_cli"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "ALL AGENTS"
        case .antigravity: return "Antigravity"
        case .codex: return "OpenAI Codex"
        case .geminiCLI: return "Gemini CLI"
        }
    }

    func matches(_ provider: AgentProvider) -> Bool {
        switch self {
        case .all: return true
        case .antigravity: return provider == .antigravityGemini || provider == .antigravityClaude
        case .codex: return provider == .codex
        case .geminiCLI: return provider == .geminiCLI
        }
    }
}

// MARK: - Currency

enum CurrencyCode: String, CaseIterable, Codable, Identifiable, Sendable {
    case usd = "USD", hkd = "HKD", eur = "EUR", gbp = "GBP", jpy = "JPY"
    case cny = "CNY", twd = "TWD", cad = "CAD", aud = "AUD"

    var id: String { rawValue }

    var menuTitle: String {
        let name = Locale(identifier: "en").localizedString(forCurrencyCode: rawValue) ?? rawValue
        return "\(name) (\(rawValue))"
    }

    static func suggested(in locale: Locale = .current) -> CurrencyCode? {
        locale.currency.flatMap { CurrencyCode(rawValue: $0.identifier) }
    }

    static func saved(_ value: String?) -> CurrencyCode {
        // Prior versions persisted "usd", "hkd", or "split". Public "split" becomes USD.
        value.flatMap { CurrencyCode(rawValue: $0.uppercased()) } ?? .usd
    }
}

// MARK: - Time Range

enum TimeRangeFilter: String, CaseIterable, Codable, Identifiable, Sendable {
    case fiveHours = "5H"
    case twentyFourHours = "24H"
    case sevenDays = "7D"
    case thirtyDays = "30D"
    case all = "ALL"

    var id: String { rawValue }

    var label: String { rawValue }

    var durationSeconds: TimeInterval? {
        switch self {
        case .fiveHours: return 5 * 3600
        case .twentyFourHours: return 24 * 3600
        case .sevenDays: return 7 * 24 * 3600
        case .thirtyDays: return 30 * 24 * 3600
        case .all: return nil
        }
    }
}

// MARK: - Usage Event & Metrics

struct UsageEvent: Identifiable, Hashable, Sendable {
    let id: String
    let timestamp: Date
    let provider: AgentProvider
    let model: String
    let sessionId: String
    let sessionTitle: String
    let freshInputTokens: Int
    let cachedInputTokens: Int
    let outputTokens: Int
    let reasoningTokens: Int
    let toolTokens: Int

    var totalInputTokens: Int { freshInputTokens + cachedInputTokens }
    var totalOutputTokens: Int { outputTokens }
    var totalTokens: Int { freshInputTokens + cachedInputTokens + outputTokens + toolTokens }
}

// MARK: - Pricing

struct ModelPriceRate: Codable, Hashable, Identifiable, Sendable {
    var id: String { pattern }
    var pattern: String
    var displayLabel: String
    var inputPerMillionUSD: Double
    var cachedPerMillionUSD: Double
    var outputPerMillionUSD: Double

    var compactPriceTag: String {
        "$\(Self.formatRate(inputPerMillionUSD))/$\(Self.formatRate(cachedPerMillionUSD))/$\(Self.formatRate(outputPerMillionUSD))"
    }

    private static func formatRate(_ v: Double) -> String {
        if v == floor(v) { return String(Int(v)) }
        if (v * 10) == floor(v * 10) { return String(format: "%.1f", v) }
        return String(format: "%.2f", v)
    }

    static let defaults: [ModelPriceRate] = [
        ModelPriceRate(pattern: "gemini 4 neon", displayLabel: "Gemini 4 Neon", inputPerMillionUSD: 3.00, cachedPerMillionUSD: 0.15, outputPerMillionUSD: 15.00),
        ModelPriceRate(pattern: "gemini 4 hydrogen", displayLabel: "Gemini 4 Hydrogen", inputPerMillionUSD: 1.25, cachedPerMillionUSD: 0.125, outputPerMillionUSD: 10.00),
        ModelPriceRate(pattern: "gemini-2.5-pro", displayLabel: "Gemini 2.5 Pro", inputPerMillionUSD: 1.25, cachedPerMillionUSD: 0.31, outputPerMillionUSD: 10.00),
        ModelPriceRate(pattern: "gemini-2.5-flash", displayLabel: "Gemini 2.5 Flash", inputPerMillionUSD: 0.30, cachedPerMillionUSD: 0.075, outputPerMillionUSD: 2.50),
        ModelPriceRate(pattern: "gemini-3-pro", displayLabel: "Gemini 3 Pro", inputPerMillionUSD: 2.00, cachedPerMillionUSD: 0.20, outputPerMillionUSD: 12.00),
        ModelPriceRate(pattern: "gemini-3-flash", displayLabel: "Gemini 3 Flash", inputPerMillionUSD: 0.50, cachedPerMillionUSD: 0.05, outputPerMillionUSD: 3.00),
        ModelPriceRate(pattern: "claude opus", displayLabel: "Claude Opus", inputPerMillionUSD: 15.00, cachedPerMillionUSD: 1.50, outputPerMillionUSD: 75.00),
        ModelPriceRate(pattern: "claude sonnet", displayLabel: "Claude Sonnet", inputPerMillionUSD: 3.00, cachedPerMillionUSD: 0.30, outputPerMillionUSD: 15.00),
        ModelPriceRate(pattern: "gpt-5.3-codex", displayLabel: "GPT-5.3 Codex", inputPerMillionUSD: 2.00, cachedPerMillionUSD: 0.20, outputPerMillionUSD: 10.00),
        ModelPriceRate(pattern: "gpt-5.2-codex", displayLabel: "GPT-5.2 Codex", inputPerMillionUSD: 1.75, cachedPerMillionUSD: 0.175, outputPerMillionUSD: 14.00),
        ModelPriceRate(pattern: "gpt-5", displayLabel: "GPT-5", inputPerMillionUSD: 1.25, cachedPerMillionUSD: 0.125, outputPerMillionUSD: 10.00),
        ModelPriceRate(pattern: "o3", displayLabel: "o3 / Codex", inputPerMillionUSD: 2.00, cachedPerMillionUSD: 0.50, outputPerMillionUSD: 8.00),
        ModelPriceRate(pattern: "o4-mini", displayLabel: "o4-mini", inputPerMillionUSD: 1.10, cachedPerMillionUSD: 0.275, outputPerMillionUSD: 4.40)
    ]
}

struct CostBreakdown: Sendable {
    let freshInputUSD: Double
    let cachedReadUSD: Double
    let outputUSD: Double
    /// How much was saved by prompt cache vs paying full input price on cached tokens
    let cacheSavingsUSD: Double

    var totalUSD: Double { freshInputUSD + cachedReadUSD + outputUSD }
}

// MARK: - Quota Configuration & Snapshots

struct AgentQuotaConfig: Codable, Hashable, Sendable {
    var fiveHourTokenLimit: Int
    var weeklyTokenLimit: Int
    var includeCachedInQuota: Bool

    static func defaultConfig(for provider: AgentProvider) -> AgentQuotaConfig {
        switch provider {
        case .antigravityGemini:
            return AgentQuotaConfig(fiveHourTokenLimit: 20_000_000, weeklyTokenLimit: 100_000_000, includeCachedInQuota: true)
        case .antigravityClaude:
            return AgentQuotaConfig(fiveHourTokenLimit: 12_000_000, weeklyTokenLimit: 60_000_000, includeCachedInQuota: true)
        case .codex:
            return AgentQuotaConfig(fiveHourTokenLimit: 15_000_000, weeklyTokenLimit: 80_000_000, includeCachedInQuota: true)
        case .geminiCLI:
            return AgentQuotaConfig(fiveHourTokenLimit: 10_000_000, weeklyTokenLimit: 50_000_000, includeCachedInQuota: true)
        }
    }
}

struct QuotaWindowSnapshot: Sendable {
    let provider: AgentProvider
    let used5hTokens: Int
    let limit5hTokens: Int
    let calls5h: Int
    let earliest5hEvent: Date?

    let used7dTokens: Int
    let limit7dTokens: Int
    let calls7d: Int
    let earliest7dEvent: Date?
    let official5h: ProviderQuotaWindow?
    let official7d: ProviderQuotaWindow?

    var remaining5hPercent: Double {
        if let official5h { return official5h.remaining }
        guard limit5hTokens > 0 else { return 100 }
        let ratio = max(0, 1.0 - (Double(used5hTokens) / Double(limit5hTokens)))
        return min(100, ratio * 100)
    }

    var remaining7dPercent: Double {
        if let official7d { return official7d.remaining }
        guard limit7dTokens > 0 else { return 100 }
        let ratio = max(0, 1.0 - (Double(used7dTokens) / Double(limit7dTokens)))
        return min(100, ratio * 100)
    }

    var remaining5hTokens: Int {
        max(0, limit5hTokens - used5hTokens)
    }

    var remaining7dTokens: Int {
        max(0, limit7dTokens - used7dTokens)
    }

    var release5hDate: Date? {
        official5h?.resetsAt ?? earliest5hEvent?.addingTimeInterval(5 * 3600)
    }

    var release7dDate: Date? {
        official7d?.resetsAt ?? earliest7dEvent?.addingTimeInterval(7 * 24 * 3600)
    }

    var statusLabel: String {
        if provider == .codex {
            if official5h != nil && official7d != nil { return "CODEX LIVE" }
            if official5h != nil || official7d != nil { return "MIXED SOURCES" }
            return "ESTIMATE"
        }
        if calls7d == 0 { return "IDLE" }
        return "LOCAL LOG"
    }
}

// MARK: - Aggregated Views

struct ModelDistributionRow: Identifiable, Sendable {
    var id: String { "\(provider.rawValue)::\(model)" }
    let model: String
    let provider: AgentProvider
    let calls: Int
    let freshInputTokens: Int
    let cachedInputTokens: Int
    let outputTokens: Int
    let totalTokens: Int
    let cost: CostBreakdown
    let priceRate: ModelPriceRate
    let shareByCost: Double
    let shareByTokens: Double
}

struct HourlySpectrumBucket: Identifiable, Sendable {
    var id: Date { hourStart }
    let hourStart: Date
    let label: String
    let totalTokens: Int
    let totalCostUSD: Double
    let calls: Int
}

struct SessionActivityItem: Identifiable, Hashable, Sendable {
    let id: String
    let provider: AgentProvider
    let title: String
    let lastActiveAt: Date
    let calls: Int
    let totalTokens: Int
    let costUSD: Double
    var isUnread: Bool
}

struct PlatformCostSummary: Identifiable, Sendable {
    var id: AgentProvider { provider }
    let provider: AgentProvider
    let calls: Int
    let totalTokens: Int
    let costUSD: Double
    let savingsUSD: Double
    let sharePercent: Double
}

struct LogSourceDiagnostic: Identifiable, Sendable {
    let id: String
    let name: String
    let path: String
    let exists: Bool
    let readable: Bool
    let filesScanned: Int
    let eventsParsed: Int
    let note: String
}

// MARK: - Formatting Helpers

enum TelemetryFormat {
    static func tokens(_ count: Int) -> String {
        let absCount = Double(count)
        if absCount >= 1_000_000_000 {
            return String(format: "%.2fB", absCount / 1_000_000_000)
        } else if absCount >= 1_000_000 {
            return String(format: "%.2fM", absCount / 1_000_000)
        } else if absCount >= 1_000 {
            return String(format: "%.1fK", absCount / 1_000)
        }
        return "\(count)"
    }

    static func compactPercent(_ pct: Double) -> String {
        if abs(pct - pct.rounded()) < 0.05 {
            return String(format: "%.0f%%", pct)
        }
        return String(format: "%.1f%%", pct)
    }

    static func currency(_ usdAmount: Double, code: CurrencyCode, unitsPerUSD: Double = 1) -> String {
        (usdAmount * unitsPerUSD).formatted(.currency(code: code.rawValue).presentation(.isoCode))
    }

    static func countdown(until target: Date?, now: Date = Date()) -> String {
        guard let target else { return "FULL" }
        let delta = Int(target.timeIntervalSince(now))
        if delta <= 0 { return "READY" }
        let days = delta / 86400
        let hours = (delta % 86400) / 3600
        let minutes = (delta % 3600) / 60
        if days > 0 {
            return "\(days)D \(hours)H"
        }
        if hours > 0 {
            return "\(hours)H \(minutes)M"
        }
        return "\(max(1, minutes))M"
    }

    static func relativeTime(from date: Date, now: Date = Date()) -> String {
        let delta = max(0, Int(now.timeIntervalSince(date)))
        if delta < 60 { return "Just now" }
        if delta < 3600 { return "\(delta / 60)m ago" }
        if delta < 86400 { return "\(delta / 3600)h ago" }
        return "\(delta / 86400)d ago"
    }
}

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
