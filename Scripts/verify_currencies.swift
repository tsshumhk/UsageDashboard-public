import Foundation

@main
struct VerifyDisplayCurrencies {
    @MainActor
    static func main() async throws {
        let suite = "UsageDashboard.CurrencyTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        func launch() -> TelemetryStore {
            TelemetryStore(defaults: defaults, startRefreshing: false)
        }

        precondition(Set(CurrencyCode.allCases.map(\.rawValue)) == Set(["USD", "HKD", "EUR", "GBP", "JPY", "CNY", "TWD", "CAD", "AUD"]))
        precondition(launch().displayCurrency == .usd)
        precondition(CurrencyCode.suggested(in: Locale(identifier: "ja_JP")) == .jpy)
        precondition(CurrencyCode.suggested(in: Locale(identifier: "zh_TW")) == .twd)
        precondition(CurrencyCode.suggested(in: Locale(identifier: "ko_KR")) == nil)
        precondition(CurrencyCode.saved("split") == .usd && CurrencyCode.saved("hkd") == .hkd)
        let date = Date().formatted(.iso8601.year().month().day().dateSeparator(.dash))
        var quotes: [CurrencyCode: CurrencyQuote] = [:]
        for code in CurrencyCode.allCases where code != .usd {
            let quote = CurrencyQuote(date: date, base: .usd, quote: code, rate: 2)
            precondition(quote.isUsable(for: code))
            precondition(!quote.isUsable(for: .usd))
            precondition(!quote.isUsable(for: code, now: .now.addingTimeInterval(8 * 86400)))
            quotes[code] = quote
        }
        defaults.set(try JSONEncoder().encode(quotes), forKey: "telemetry.currencyQuotes")
        for code in CurrencyCode.allCases {
            defaults.set(code.rawValue, forKey: "telemetry.currencyMode")
            let store = launch()
            precondition(store.displayCurrency == code && store.effectiveCurrency == code)
            let rendered = AgentProvider.allCases.map { store.formatCost(10, for: $0) }
            precondition(Set(rendered).count == 1 && rendered[0].contains(code.rawValue))
            precondition(rendered[0].contains(code == .usd ? "10" : "20"))
        }
        defaults.removeObject(forKey: "telemetry.currencyQuotes")
        defaults.set("TWD", forKey: "telemetry.currencyMode")
        let fallback = launch()
        precondition(fallback.displayCurrency == .twd && fallback.effectiveCurrency == .usd)
        precondition(fallback.formatCost(10).contains("USD"))
        precondition(fallback.currencyStatus.contains("showing USD"))
        fallback.selectCurrency(.usd)
        precondition(launch().displayCurrency == .usd)
        if CommandLine.arguments.contains("--live") {
            try await withThrowingTaskGroup(of: Void.self) { group in
                for code in CurrencyCode.allCases where code != .usd {
                    group.addTask {
                        let quote = try await CurrencyQuotes.fetch(code)
                        print("Reference quote verified: \(quote.quote.rawValue) (\(quote.date))")
                    }
                }
                try await group.waitForAll()
            }
        }
        print("Currency selection, locale suggestion, conversion, fallback, and preferences passed.")
    }
}
