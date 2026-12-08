import Foundation

@main
enum ProviderQuotaTests {
    static func main() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let payload = ["rate_limits": [
            "limit_id": "codex",
            "primary": ["used_percent": 100, "window_minutes": 300, "resets_at": 1_800_003_600],
            "secondary": ["used_percent": 20, "window_minutes": 10_080, "resets_at": 1_800_086_400]
        ]] as [String: Any]
        let codex = ProviderQuotaDecoder.codex(payload, observedAt: now)
        precondition(codex.fiveHour?.remaining == 0)
        precondition(codex.sevenDay?.remaining == 80)
        precondition(codex.fiveHour?.isCurrent(at: now, maxAge: 3600) == true)
        precondition(codex.fiveHour?.isCurrent(at: now.addingTimeInterval(3600), maxAge: 7200) == false)
        precondition(codex.sevenDay?.isCurrent(at: now.addingTimeInterval(3601), maxAge: 3600) == false)
        let malformed = ["rate_limits": ["primary": ["used_percent": true, "window_minutes": 300, "resets_at": 1_800_003_600]]] as [String: Any]
        precondition(ProviderQuotaDecoder.codex(malformed, observedAt: now).fiveHour == nil)

        var newest = codex
        newest.merge(ProviderQuotaDecoder.codex(payload, observedAt: now.addingTimeInterval(-10)))
        precondition(newest.fiveHour?.observedAt == now)

        let ag = #"{"command":{"data":{"groups":[{"buckets":[{"id":"gemini-5h","remaining_fraction":0.25},{"id":"3p-weekly","remaining_fraction":1,"reset_time":"1970-01-01T00:00:00Z"},{"id":"gemini-weekly","remaining_fraction":2}]}]}}}"#
        let quota = ProviderQuotaDecoder.antigravity(Data(ag.utf8), observedAt: now)
        precondition(quota?.gemini.fiveHour?.remaining == 25)
        precondition(quota?.gemini.sevenDay == nil)
        precondition(quota?.thirdParty.sevenDay?.remaining == 100)
        precondition(quota?.thirdParty.sevenDay?.resetsAt == nil)
        precondition(ProviderQuotaDecoder.antigravity(Data("{}".utf8), observedAt: now) == nil)
        print("Provider quota fixture checks passed")
    }
}
