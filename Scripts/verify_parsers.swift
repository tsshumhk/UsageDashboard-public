import Foundation

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

@main
struct VerifyParsers {
    static func main() throws {
        // 1. Currency defaults: USD for Codex, HKD for Antigravity & Gemini CLI
        check(CurrencyDisplayMode.splitNative.currency(for: .codex) == .usd, "Codex native currency must be USD")
        check(CurrencyDisplayMode.splitNative.currency(for: .antigravityGemini) == .hkd, "AG Gemini must be HKD")
        check(CurrencyDisplayMode.splitNative.currency(for: .antigravityClaude) == .hkd, "AG Claude must be HKD")
        check(CurrencyDisplayMode.splitNative.currency(for: .geminiCLI) == .hkd, "Gemini CLI must be HKD")
        check(CurrencyDisplayMode.hkdOnly.currency(for: .codex) == .hkd, "hkdOnly override")
        check(CurrencyDisplayMode.usdOnly.currency(for: .antigravityGemini) == .usd, "usdOnly override")

        // 2. Antigravity parser + model switch classification
        let agTmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("ag-verify-\(UUID().uuidString)", isDirectory: true)
        let agLogs = agTmp.appendingPathComponent("conv-1234/.system_generated/logs", isDirectory: true)
        try FileManager.default.createDirectory(at: agLogs, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: agTmp) }

        let agJSONL = """
        {"step_index":0,"source":"USER_EXPLICIT","type":"USER_INPUT","status":"DONE","created_at":"2026-12-06T07:00:00Z","content":"<USER_REQUEST>\\nBuild dashboard\\n</USER_REQUEST>\\n<USER_SETTINGS_CHANGE>\\nThe user changed setting `Model Selection` from None to Gemini 4 Neon Xhigh.\\n</USER_SETTINGS_CHANGE>"}
        {"step_index":1,"source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","created_at":"2026-12-06T07:00:10Z","input_tokens":10000,"cache_read_tokens":50000,"output_tokens":1200}
        {"step_index":2,"source":"USER_EXPLICIT","type":"USER_INPUT","status":"DONE","created_at":"2026-12-06T07:05:00Z","content":"<USER_SETTINGS_CHANGE>\\nThe user changed setting `Model Selection` from Gemini 4 Neon Xhigh to Claude Opus 4.5 Medium.\\n</USER_SETTINGS_CHANGE>"}
        {"step_index":3,"source":"MODEL","type":"PLANNER_RESPONSE","status":"DONE","created_at":"2026-12-06T07:05:10Z","input_tokens":4000,"cache_read_tokens":60000,"output_tokens":800}
        """
        try agJSONL.write(to: agLogs.appendingPathComponent("transcript.jsonl"), atomically: true, encoding: .utf8)

        let agOut = AntigravityLogParser.parse(directory: agTmp)
        check(agOut.events.count == 2, "AG events count == 2")
        check(agOut.events[0].provider == .antigravityGemini, "AG event 0 is Gemini")
        check(agOut.events[0].model == "Gemini 4 Neon Xhigh", "AG model 0 parsed")
        check(agOut.events[0].freshInputTokens == 10000, "AG fresh input")
        check(agOut.events[0].cachedInputTokens == 50000, "AG cached input")
        check(agOut.events[0].outputTokens == 1200, "AG output")
        check(agOut.events[0].sessionTitle == "Build dashboard", "AG title extracted")
        check(agOut.events[1].provider == .antigravityClaude, "AG event 1 switched to Claude")

        // 3. Codex parser delta calculation
        let cxTmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("codex-verify-\(UUID().uuidString)", isDirectory: true)
        let cxDay = cxTmp.appendingPathComponent("2026/12/06", isDirectory: true)
        try FileManager.default.createDirectory(at: cxDay, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: cxTmp) }

        let cxJSONL = """
        {"timestamp":"2026-12-06T06:00:00.000Z","type":"session_meta","payload":{"id":"adfd22d95e","cwd":"/tmp/my-app","model":"gpt-5.3-codex"}}
        {"timestamp":"2026-12-06T06:01:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":15000,"cached_input_tokens":10000,"output_tokens":500,"reasoning_output_tokens":100}}}}
        {"timestamp":"2026-12-06T06:02:00.000Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":25000,"cached_input_tokens":18000,"output_tokens":900,"reasoning_output_tokens":200}}}}
        """
        try cxJSONL.write(to: cxDay.appendingPathComponent("rollout-2026-12-06-adfd.jsonl"), atomically: true, encoding: .utf8)

        let cxOut = CodexLogParser.parse(directory: cxTmp)
        check(cxOut.events.count == 2, "Codex events count == 2")
        check(cxOut.events[0].freshInputTokens == 5000, "Codex turn 1 fresh")
        check(cxOut.events[0].cachedInputTokens == 10000, "Codex turn 1 cached")
        check(cxOut.events[1].freshInputTokens == 2000, "Codex turn 2 delta fresh")
        check(cxOut.events[1].cachedInputTokens == 8000, "Codex turn 2 delta cached")
        check(cxOut.events[1].outputTokens == 400, "Codex turn 2 delta output")

        // 4. Gemini CLI parser
        let gcTmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("gcli-verify-\(UUID().uuidString)", isDirectory: true)
        let gcChats = gcTmp.appendingPathComponent("project-alpha/chats", isDirectory: true)
        try FileManager.default.createDirectory(at: gcChats, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: gcTmp) }

        let gcJSON = """
        {
          "messages": [
            {"type": "user", "text": "hello"},
            {
              "type": "gemini",
              "model": "gemini-3-flash-preview",
              "timestamp": "2026-12-06T05:30:00.000Z",
              "tokens": {
                "input": 6543,
                "output": 48,
                "cached": 2000,
                "thoughts": 138,
                "tool": 0,
                "total": 6729
              }
            }
          ]
        }
        """
        try gcJSON.write(to: gcChats.appendingPathComponent("session-01.json"), atomically: true, encoding: .utf8)

        let gcOut = GeminiCLILogParser.parse(directory: gcTmp)
        check(gcOut.events.count == 1, "Gemini CLI events count == 1")
        check(gcOut.events[0].freshInputTokens == 4543, "Gemini CLI fresh input")
        check(gcOut.events[0].cachedInputTokens == 2000, "Gemini CLI cached")
        check(gcOut.events[0].outputTokens == 186, "Gemini CLI output + thoughts")

        // 5. Formatting
        check(TelemetryFormat.tokens(7_180_000) == "7.18M", "Token M format")
        check(TelemetryFormat.tokens(164_800) == "164.8K", "Token K format")
        check(TelemetryFormat.currency(10.0, code: .usd, hkdPerUSD: 7.83) == "$10.00", "USD format")
        check(TelemetryFormat.currency(10.0, code: .hkd, hkdPerUSD: 7.83) == "HK$78.30", "HKD format")

        print("PASS: Currency, parser and formatting checks succeeded using synthetic fixtures.")
    }
}
