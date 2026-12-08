import Foundation
import CoreFoundation

// MARK: - Shared Helpers

enum LogParsingHelpers {
    static func parseISO8601(_ string: String?) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        let fracStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        if let d = try? fracStyle.parse(string) {
            return d
        }
        return try? Date.ISO8601FormatStyle().parse(string)
    }

    static func findFiles(
        in directory: URL,
        matching predicate: (URL) -> Bool
    ) -> [URL] {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsPackageDescendants]
        ) else {
            return []
        }

        var results: [URL] = []
        for case let fileURL as URL in enumerator {
            if predicate(fileURL) {
                results.append(fileURL)
            }
        }
        return results
    }

    static func extractJSONLines(from url: URL) -> [[String: Any]] {
        guard let data = try? Data(contentsOf: url),
              let content = String(data: data, encoding: .utf8) else {
            return []
        }

        var rows: [[String: Any]] = []
        content.enumerateLines { line, _ in
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  let lineData = trimmed.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                return
            }
            rows.append(obj)
        }
        return rows
    }

    static func intValue(_ any: Any?) -> Int {
        if let i = any as? Int { return i }
        if let d = any as? Double { return Int(d) }
        if let s = any as? String, let i = Int(s) { return i }
        return 0
    }
}

struct ParserOutput: Sendable {
    let events: [UsageEvent]
    let diagnostic: LogSourceDiagnostic
    var reportedQuota = ProviderQuotaReadings()
}

// MARK: - Antigravity Parser

enum AntigravityLogParser {
    static func defaultDirectory() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/antigravity/brain", isDirectory: true)
    }

    static func parse(directory: URL) -> ParserOutput {
        let fm = FileManager.default
        let exists = fm.fileExists(atPath: directory.path)
        let readable = fm.isReadableFile(atPath: directory.path)

        guard exists && readable else {
            return ParserOutput(
                events: [],
                diagnostic: LogSourceDiagnostic(
                    id: "antigravity",
                    name: "Antigravity Transcripts",
                    path: directory.path,
                    exists: exists,
                    readable: readable,
                    filesScanned: 0,
                    eventsParsed: 0,
                    note: exists ? "Permission required (use Grant Access)" : "Directory not found"
                )
            )
        }

        let transcriptFiles = LogParsingHelpers.findFiles(in: directory) { url in
            url.lastPathComponent == "transcript.jsonl" &&
            url.path.contains("/.system_generated/logs/")
        }

        var events: [UsageEvent] = []
        for fileURL in transcriptFiles {
            let convURL = fileURL
                .deletingLastPathComponent() // logs
                .deletingLastPathComponent() // .system_generated
                .deletingLastPathComponent() // <uuid>
            let sessionId = convURL.lastPathComponent
            let shortTitle = resolveConversationTitle(convURL: convURL, fallbackId: sessionId)

            let rows = LogParsingHelpers.extractJSONLines(from: fileURL)
            var currentModel = "Gemini 4 Hydrogen"
            var resolvedTitle = shortTitle

            for row in rows {
                let type = row["type"] as? String ?? ""
                if type == "USER_INPUT", let content = row["content"] as? String {
                    if let switched = extractModelSelection(from: content) {
                        currentModel = switched
                    }
                    if resolvedTitle == shortTitle, let userSnippet = extractUserPromptTitle(from: content) {
                        resolvedTitle = userSnippet
                    }
                }

                if type == "PLANNER_RESPONSE" {
                    let inputTokens = LogParsingHelpers.intValue(row["input_tokens"])
                    let cacheRead = LogParsingHelpers.intValue(row["cache_read_tokens"])
                    let outputTokens = LogParsingHelpers.intValue(row["output_tokens"])
                    guard inputTokens + cacheRead + outputTokens > 0 else { continue }

                    let modelName = (row["model"] as? String) ?? currentModel
                    let timestamp = LogParsingHelpers.parseISO8601(row["created_at"] as? String) ?? Date()
                    let stepIndex = LogParsingHelpers.intValue(row["step_index"])
                    let provider = classifyProvider(model: modelName)

                    events.append(UsageEvent(
                        id: "ag:\(sessionId):\(stepIndex)",
                        timestamp: timestamp,
                        provider: provider,
                        model: modelName,
                        sessionId: sessionId,
                        sessionTitle: resolvedTitle,
                        freshInputTokens: inputTokens,
                        cachedInputTokens: cacheRead,
                        outputTokens: outputTokens,
                        reasoningTokens: 0,
                        toolTokens: 0
                    ))
                }
            }
        }

        return ParserOutput(
            events: events,
            diagnostic: LogSourceDiagnostic(
                id: "antigravity",
                name: "Antigravity Transcripts",
                path: directory.path,
                exists: true,
                readable: true,
                filesScanned: transcriptFiles.count,
                eventsParsed: events.count,
                note: transcriptFiles.isEmpty ? "No transcript.jsonl files found yet" : "OK"
            )
        )
    }

    private static func classifyProvider(model: String) -> AgentProvider {
        let lower = model.lowercased()
        if lower.contains("claude") || lower.contains("opus") || lower.contains("sonnet") || lower.contains("gpt") {
            return .antigravityClaude
        }
        return .antigravityGemini
    }

    private static func extractModelSelection(from content: String) -> String? {
        // Example: "The user changed setting `Model Selection` from None to Gemini 4 Hydrogen (High)."
        let marker = "Model Selection` from "
        guard let markerRange = content.range(of: marker) else { return nil }
        let suffix = content[markerRange.upperBound...]
        guard let toRange = suffix.range(of: " to ") else { return nil }
        let afterTo = suffix[toRange.upperBound...]
        if let endDot = afterTo.firstIndex(of: ".") {
            let candidate = String(afterTo[..<endDot]).trimmingCharacters(in: .whitespacesAndNewlines)
            return candidate.isEmpty ? nil : candidate
        }
        return nil
    }

    private static func resolveConversationTitle(convURL: URL, fallbackId: String) -> String {
        let taskURL = convURL.appendingPathComponent("task.md")
        if let text = try? String(contentsOf: taskURL, encoding: .utf8) {
            for line in text.components(separatedBy: .newlines) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("# ") {
                    let title = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                    if !title.isEmpty { return String(title.prefix(42)) }
                }
            }
        }
        return "AG \(String(fallbackId.prefix(8)))"
    }

    private static func extractUserPromptTitle(from content: String) -> String? {
        guard let start = content.range(of: "<USER_REQUEST>"),
              let end = content.range(of: "</USER_REQUEST>") else {
            return nil
        }
        let body = content[start.upperBound..<end.lowerBound]
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return nil }
        let firstLine = body.components(separatedBy: .newlines).first ?? body
        let cleaned = firstLine.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : String(cleaned.prefix(38))
    }
}

// MARK: - OpenAI Codex Parser

enum CodexLogParser {
    static func defaultDirectory() -> URL {
        if let env = ProcessInfo.processInfo.environment["CODEX_HOME"], !env.isEmpty {
            return URL(fileURLWithPath: env, isDirectory: true).appendingPathComponent("sessions", isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/sessions", isDirectory: true)
    }

    static func parse(directory: URL) -> ParserOutput {
        let fm = FileManager.default
        let exists = fm.fileExists(atPath: directory.path)
        let readable = fm.isReadableFile(atPath: directory.path)

        guard exists && readable else {
            return ParserOutput(
                events: [],
                diagnostic: LogSourceDiagnostic(
                    id: "codex",
                    name: "OpenAI Codex Sessions",
                    path: directory.path,
                    exists: exists,
                    readable: readable,
                    filesScanned: 0,
                    eventsParsed: 0,
                    note: exists ? "Permission required (use Grant Access)" : "Directory not found"
                )
            )
        }

        let files = LogParsingHelpers.findFiles(in: directory) { url in
            url.pathExtension.lowercased() == "jsonl"
        }

        var events: [UsageEvent] = []
        var reportedQuota = ProviderQuotaReadings()
        for fileURL in files {
            let rows = LogParsingHelpers.extractJSONLines(from: fileURL)
            var sessionId = fileURL.deletingPathExtension().lastPathComponent
            if sessionId.hasPrefix("rollout-") {
                sessionId = String(sessionId.suffix(12))
            }
            var sessionTitle = "Codex \(String(sessionId.prefix(8)))"
            var currentModel = "gpt-5.3-codex"
            var prevTotals = (input: 0, cached: 0, output: 0, reasoning: 0)
            var turnSeq = 0

            for row in rows {
                let rowType = row["type"] as? String ?? ""
                let payload = row["payload"] as? [String: Any]

                if rowType == "event_msg", let payload,
                   (payload["type"] as? String) == "token_count",
                   let recordedAt = LogParsingHelpers.parseISO8601(row["timestamp"] as? String),
                   recordedAt.timeIntervalSinceNow <= 60 {
                    reportedQuota.merge(ProviderQuotaDecoder.codex(payload, observedAt: recordedAt))
                }

                if rowType == "session_meta", let payload {
                    if let id = payload["id"] as? String, !id.isEmpty {
                        sessionId = id
                        sessionTitle = "Codex \(String(id.prefix(8)))"
                    }
                    if let cwd = payload["cwd"] as? String, !cwd.isEmpty {
                        let folder = URL(fileURLWithPath: cwd).lastPathComponent
                        if !folder.isEmpty {
                            sessionTitle = "\(folder) · \(String(sessionId.prefix(6)))"
                        }
                    }
                    if let model = payload["model"] as? String, !model.isEmpty {
                        currentModel = model
                    }
                } else if rowType == "turn_context", let payload {
                    if let model = payload["model"] as? String, !model.isEmpty {
                        currentModel = model
                    }
                } else if rowType == "event_msg", let payload,
                          (payload["type"] as? String) == "token_count",
                          let info = payload["info"] as? [String: Any] {
                    let timestamp = LogParsingHelpers.parseISO8601(row["timestamp"] as? String) ?? Date()

                    var deltaInputTotal = 0
                    var deltaCached = 0
                    var deltaOutput = 0
                    var deltaReasoning = 0

                    if let total = info["total_token_usage"] as? [String: Any] {
                        let curIn = LogParsingHelpers.intValue(total["input_tokens"])
                        let curCached = LogParsingHelpers.intValue(total["cached_input_tokens"])
                        let curOut = LogParsingHelpers.intValue(total["output_tokens"])
                        let curReason = LogParsingHelpers.intValue(total["reasoning_output_tokens"])

                        if curIn < prevTotals.input || curOut < prevTotals.output {
                            if let last = info["last_token_usage"] as? [String: Any] {
                                deltaInputTotal = LogParsingHelpers.intValue(last["input_tokens"])
                                deltaCached = LogParsingHelpers.intValue(last["cached_input_tokens"])
                                deltaOutput = LogParsingHelpers.intValue(last["output_tokens"])
                                deltaReasoning = LogParsingHelpers.intValue(last["reasoning_output_tokens"])
                            } else {
                                deltaInputTotal = curIn
                                deltaCached = curCached
                                deltaOutput = curOut
                                deltaReasoning = curReason
                            }
                        } else {
                            deltaInputTotal = curIn - prevTotals.input
                            deltaCached = max(0, curCached - prevTotals.cached)
                            deltaOutput = curOut - prevTotals.output
                            deltaReasoning = max(0, curReason - prevTotals.reasoning)
                        }

                        prevTotals = (curIn, curCached, curOut, curReason)
                    } else if let last = info["last_token_usage"] as? [String: Any] {
                        deltaInputTotal = LogParsingHelpers.intValue(last["input_tokens"])
                        deltaCached = LogParsingHelpers.intValue(last["cached_input_tokens"])
                        deltaOutput = LogParsingHelpers.intValue(last["output_tokens"])
                        deltaReasoning = LogParsingHelpers.intValue(last["reasoning_output_tokens"])
                    }

                    guard deltaInputTotal + deltaCached + deltaOutput > 0 else { continue }
                    let freshInput = max(0, deltaInputTotal - deltaCached)
                    turnSeq += 1

                    events.append(UsageEvent(
                        id: "codex:\(sessionId):\(turnSeq)",
                        timestamp: timestamp,
                        provider: .codex,
                        model: currentModel,
                        sessionId: sessionId,
                        sessionTitle: sessionTitle,
                        freshInputTokens: freshInput,
                        cachedInputTokens: deltaCached,
                        outputTokens: deltaOutput,
                        reasoningTokens: deltaReasoning,
                        toolTokens: 0
                    ))
                }
            }
        }

        return ParserOutput(
            events: events,
            diagnostic: LogSourceDiagnostic(
                id: "codex",
                name: "OpenAI Codex Sessions",
                path: directory.path,
                exists: true,
                readable: true,
                filesScanned: files.count,
                eventsParsed: events.count,
                note: files.isEmpty ? "No rollout *.jsonl files found yet" : "OK"
            ),
            reportedQuota: reportedQuota
        )
    }
}

// MARK: - Gemini CLI Parser

enum GeminiCLILogParser {
    static func defaultDirectory() -> URL {
        if let env = ProcessInfo.processInfo.environment["GEMINI_DATA_DIR"], !env.isEmpty {
            let first = env.split(separator: ",").first.map(String.init) ?? env
            let trimmed = first.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return URL(fileURLWithPath: trimmed, isDirectory: true)
            }
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/tmp", isDirectory: true)
    }

    static func parse(directory: URL) -> ParserOutput {
        let fm = FileManager.default
        let exists = fm.fileExists(atPath: directory.path)
        let readable = fm.isReadableFile(atPath: directory.path)

        guard exists && readable else {
            return ParserOutput(
                events: [],
                diagnostic: LogSourceDiagnostic(
                    id: "gemini_cli",
                    name: "Gemini CLI Sessions",
                    path: directory.path,
                    exists: exists,
                    readable: readable,
                    filesScanned: 0,
                    eventsParsed: 0,
                    note: exists ? "Permission required (use Grant Access)" : "Directory not found"
                )
            )
        }

        let files = LogParsingHelpers.findFiles(in: directory) { url in
            let name = url.lastPathComponent.lowercased()
            let ext = url.pathExtension.lowercased()
            return (ext == "json" || ext == "jsonl") &&
                (name.hasPrefix("session-") || url.path.contains("/chats/"))
        }

        var events: [UsageEvent] = []
        for fileURL in files {
            let sessionId = fileURL.deletingPathExtension().lastPathComponent
            let projectSlug = fileURL
                .deletingLastPathComponent() // chats
                .deletingLastPathComponent() // <project>
                .lastPathComponent
            let sessionTitle = "G-CLI \(String(projectSlug.prefix(12)))"

            let messages = extractMessages(from: fileURL)
            for (idx, msg) in messages.enumerated() {
                let msgType = (msg["type"] as? String ?? "").lowercased()
                guard msgType == "gemini" || msgType == "model" || msg["tokens"] != nil else { continue }
                guard let tokens = msg["tokens"] as? [String: Any] else { continue }

                let rawInput = LogParsingHelpers.intValue(tokens["input"])
                let cached = LogParsingHelpers.intValue(tokens["cached"])
                let output = LogParsingHelpers.intValue(tokens["output"])
                let thoughts = LogParsingHelpers.intValue(tokens["thoughts"])
                let tool = LogParsingHelpers.intValue(tokens["tool"])
                let total = LogParsingHelpers.intValue(tokens["total"])

                guard rawInput + cached + output + thoughts + tool + total > 0 else { continue }

                // Gemini CLI sometimes reports `input` inclusive of `cached`, and sometimes separate.
                // Check total if present to infer accurately.
                let freshInput: Int
                if total > 0 && rawInput >= cached && (rawInput + output + thoughts + tool) == total {
                    freshInput = rawInput - cached
                } else {
                    freshInput = rawInput
                }

                let modelName = (msg["model"] as? String) ?? "gemini-2.5-pro"
                let timestamp = LogParsingHelpers.parseISO8601(msg["timestamp"] as? String) ?? Date()

                events.append(UsageEvent(
                    id: "gcli:\(sessionId):\(idx)",
                    timestamp: timestamp,
                    provider: .geminiCLI,
                    model: modelName,
                    sessionId: sessionId,
                    sessionTitle: sessionTitle,
                    freshInputTokens: freshInput,
                    cachedInputTokens: cached,
                    outputTokens: output + thoughts,
                    reasoningTokens: thoughts,
                    toolTokens: tool
                ))
            }
        }

        return ParserOutput(
            events: events,
            diagnostic: LogSourceDiagnostic(
                id: "gemini_cli",
                name: "Gemini CLI Sessions",
                path: directory.path,
                exists: true,
                readable: true,
                filesScanned: files.count,
                eventsParsed: events.count,
                note: files.isEmpty ? "No session-*.json files found yet" : "OK"
            )
        )
    }

    private static func extractMessages(from fileURL: URL) -> [[String: Any]] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        if fileURL.pathExtension.lowercased() == "jsonl" {
            return LogParsingHelpers.extractJSONLines(from: fileURL)
        }
        if let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let messages = dict["messages"] as? [[String: Any]] {
            return messages
        }
        if let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            return arr
        }
        return []
    }
}

// MARK: - Explicit Sample Preview Generator (Opt-in only)

enum SampleTelemetryGenerator {
    static func makeSampleEvents(now: Date = Date()) -> [UsageEvent] {
        var events: [UsageEvent] = []
        let presets: [(AgentProvider, String, String, Int, Int, Int, TimeInterval)] = [
            (.antigravityGemini, "Gemini 4 Neon Xhigh", "UsageDashboard · HUD", 24_000, 320_000, 1_450, -35 * 60),
            (.antigravityGemini, "Gemini 4 Neon Xhigh", "UsageDashboard · HUD", 38_000, 410_000, 2_100, -90 * 60),
            (.antigravityGemini, "Gemini 4 Hydrogen High", "Chrome_bookmark", 19_000, 145_000, 980, -3 * 3600),
            (.antigravityGemini, "Gemini 4 Neon Medium", "web-font-end-design", 22_000, 180_000, 1_120, -8 * 3600),
            (.antigravityClaude, "Claude Opus 4.5 Medium", "API Architecture", 18_500, 260_000, 1_900, -2 * 3600),
            (.antigravityClaude, "Claude Sonnet 4.5", "UI Polish", 12_400, 110_000, 840, -14 * 3600),
            (.codex, "gpt-5.3-codex", "adfd22d95e", 16_000, 480_000, 2_600, -45 * 60),
            (.codex, "gpt-5.3-codex", "b434a27eb1", 29_000, 620_000, 3_100, -5 * 3600),
            (.codex, "gpt-5.2-codex", "2c4c8651b9", 14_000, 290_000, 1_400, -11 * 3600),
            (.geminiCLI, "gemini-2.5-pro", "cli-refactor", 15_200, 130_000, 1_250, -4 * 3600),
            (.geminiCLI, "gemini-3-flash-preview", "quick-scripts", 8_400, 52_000, 640, -19 * 3600)
        ]

        for (i, item) in presets.enumerated() {
            for repeatIdx in 0..<4 {
                let offset = item.6 - TimeInterval(repeatIdx * 2400)
                events.append(UsageEvent(
                    id: "sample:\(i):\(repeatIdx)",
                    timestamp: now.addingTimeInterval(offset),
                    provider: item.0,
                    model: item.1,
                    sessionId: "sample-\(item.0.rawValue)-\(i)",
                    sessionTitle: item.2,
                    freshInputTokens: item.3,
                    cachedInputTokens: item.4,
                    outputTokens: item.5,
                    reasoningTokens: item.5 / 3,
                    toolTokens: 0
                ))
            }
        }
        return events
    }
}

// MARK: - Provider-reported quota

struct ProviderQuotaWindow: Sendable {
    let remaining: Double
    let observedAt: Date
    let resetsAt: Date?

    func isCurrent(at now: Date, maxAge: TimeInterval) -> Bool {
        let age = now.timeIntervalSince(observedAt)
        return age >= -60 && age <= maxAge && (resetsAt.map { $0 > now } ?? true)
    }
}

struct ProviderQuotaReadings: Sendable {
    var fiveHour: ProviderQuotaWindow?
    var sevenDay: ProviderQuotaWindow?

    mutating func merge(_ other: Self) {
        if let value = other.fiveHour, fiveHour.map({ $0.observedAt <= value.observedAt }) ?? true {
            fiveHour = value
        }
        if let value = other.sevenDay, sevenDay.map({ $0.observedAt <= value.observedAt }) ?? true {
            sevenDay = value
        }
    }
}

struct AntigravityOfficialQuotas: Sendable {
    var gemini = ProviderQuotaReadings()
    var thirdParty = ProviderQuotaReadings()
}

enum ProviderQuotaDecoder {
    private static func number(_ any: Any?) -> Double? {
        guard let n = any as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
              n.doubleValue.isFinite else { return nil }
        return n.doubleValue
    }

    static func codex(_ payload: [String: Any], observedAt: Date) -> ProviderQuotaReadings {
        var result = ProviderQuotaReadings()
        guard let limits = payload["rate_limits"] as? [String: Any],
              limits["limit_id"] == nil || limits["limit_id"] is NSNull || (limits["limit_id"] as? String) == "codex"
        else { return result }
        for key in ["primary", "secondary"] {
            guard let slot = limits[key] as? [String: Any],
                  let used = number(slot["used_percent"]), (0...100).contains(used),
                  let seconds = number(slot["resets_at"]), seconds > 0,
                  let minutes = number(slot["window_minutes"]) else { continue }
            let window = ProviderQuotaWindow(remaining: 100 - used, observedAt: observedAt,
                                             resetsAt: Date(timeIntervalSince1970: seconds))
            if minutes == 300 { result.fiveHour = window }
            if minutes == 10080 { result.sevenDay = window }
        }
        return result
    }

    static func antigravity(_ data: Data, observedAt: Date) -> AntigravityOfficialQuotas? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let command = root["command"] as? [String: Any],
              let body = command["data"] as? [String: Any],
              let groups = body["groups"] as? [[String: Any]] else { return nil }

        var result = AntigravityOfficialQuotas()
        var found = false
        for group in groups {
            guard let buckets = group["buckets"] as? [[String: Any]] else { continue }
            for bucket in buckets {
                guard let fraction = number(bucket["remaining_fraction"]), (0...1).contains(fraction),
                      let id = bucket["id"] as? String else { continue }
                let reset: Date?
                if let rawReset = bucket["reset_time"], !(rawReset is NSNull) {
                    guard let date = LogParsingHelpers.parseISO8601(rawReset as? String) else { continue }
                    reset = date.timeIntervalSince1970 == 0 && fraction == 1 ? nil : date
                } else {
                    reset = nil
                }
                let reading = ProviderQuotaWindow(remaining: fraction * 100, observedAt: observedAt, resetsAt: reset)
                switch id.lowercased() {
                case "gemini-5h": result.gemini.fiveHour = reading
                case "gemini-weekly": result.gemini.sevenDay = reading
                case "3p-5h": result.thirdParty.fiveHour = reading
                case "3p-weekly": result.thirdParty.sevenDay = reading
                default: continue
                }
                found = true
            }
        }
        return found ? result : nil
    }
}
