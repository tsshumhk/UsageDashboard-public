import Foundation

struct CurrencyQuote: Codable, Equatable, Sendable {
    let date: String
    let base: CurrencyCode
    let quote: CurrencyCode
    let rate: Double

    func isUsable(for code: CurrencyCode, now: Date = .now) -> Bool {
        guard base == .usd, quote == code, code != .usd, rate.isFinite, rate > 0,
              date.count == 10, let day = try? Date(date, strategy: .iso8601.year().month().day().dateSeparator(.dash))
        else { return false }
        let hours = now.timeIntervalSince(day)
        return hours >= -86400 && hours < 7 * 86400
    }
}

enum CurrencyQuotes {
    enum QuoteError: Error { case invalidQuote }

    static func fetch(_ code: CurrencyCode) async throws -> CurrencyQuote {
        // Only the public USD/currency pair is sent. No account or usage data is included.
        guard code != .usd,
              let url = URL(string: "https://api.frankfurter.dev/v2/rate/USD/\(code.rawValue)") else {
            throw QuoteError.invalidQuote
        }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, data.count <= 4096
        else { throw QuoteError.invalidQuote }
        let value = try JSONDecoder().decode(CurrencyQuote.self, from: data)
        guard value.isUsable(for: code) else { throw QuoteError.invalidQuote }
        return value
    }
}
