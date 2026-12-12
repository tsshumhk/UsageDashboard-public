import Foundation

@main
enum ProviderQuotaTests {
    static func main() throws {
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
        try verifyCodexAppServer()
        if ProcessInfo.processInfo.environment["USAGE_DASHBOARD_TEST_LIVE_CODEX"] == "1" {
            let live = CodexQuotaCheck.fetch()
            precondition(live?.fiveHour != nil && live?.sevenDay != nil, "Live Codex quota unavailable")
            print("Read both live Codex windows without submitting a prompt")
        }
        print("Provider quota fixture checks passed")
    }
    static func verifyCodexAppServer() throws {
        let now = Date(timeIntervalSince1970: 1000)
        let response: [String: Any] = ["rateLimits": [
            "limitId": "codex",
            "primary": ["usedPercent": 23, "windowDurationMins": 300, "resetsAt": 999],
            "secondary": ["usedPercent": 41, "windowDurationMins": 10080, "resetsAt": 9000]
        ]]
        let staleWindow = CodexQuotaCheck.decode(response, observedAt: now)
        precondition(staleWindow?.fiveHour == nil && staleWindow?.sevenDay?.remaining == 59)
        precondition(staleWindow?.sevenDay?.isCurrent(at: now.addingTimeInterval(181), maxAge: CodexQuotaCheck.maxAge) == false)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let fake = dir.appendingPathComponent("codex")
        let reset = Int(Date().timeIntervalSince1970) + 900
        try """
        #!/bin/sh
        [ "$1" = app-server ] || exit 2
        IFS= read -r first || exit 3
        case "$first" in *'"method":"initialize"'*) ;; *) exit 4 ;; esac
        printf '%s\\n' '{"id":1,"result":{"userAgent":"fake"}}'
        IFS= read -r second || exit 5
        case "$second" in *'"method":"initialized"'*) ;; *) exit 6 ;; esac
        IFS= read -r third || exit 7
        case "$third" in *'"method":"account/rateLimits/read"'*) ;; *) exit 8 ;; esac
        printf '%s\\n' '{"id":2,"result":{"rateLimitsByLimitId":{"codex":{"limitId":"codex","primary":{"usedPercent":23,"windowDurationMins":300,"resetsAt":\(reset)},"secondary":{"usedPercent":41,"windowDurationMins":10080,"resetsAt":\(reset)}}}}}'
        """.write(to: fake, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fake.path)
        let quota = CodexQuotaCheck.fetch(executable: fake)
        precondition(quota?.fiveHour?.remaining == 77 && quota?.sevenDay?.remaining == 59)
        try "#!/bin/sh\nexit 1\n".write(to: fake, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fake.path)
        precondition(CodexQuotaCheck.fetch(executable: fake, timeout: 1) == nil)
    }
}
