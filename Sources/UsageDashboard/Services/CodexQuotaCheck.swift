import Foundation
import Darwin

/// Reads the signed-in account's quota without sending a prompt or reading credential files.
enum CodexQuotaCheck {
    static let maxAge: TimeInterval = 180

    static func fetch(executable: URL? = nil, timeout: TimeInterval = 8) -> ProviderQuotaReadings? {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let candidates = [home.appendingPathComponent(".local/bin/codex").path,
                          home.appendingPathComponent(".npm-global/bin/codex").path,
                          "/opt/homebrew/bin/codex", "/usr/local/bin/codex"] +
            (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":")
                .filter { $0.hasPrefix("/") }.map { String($0) + "/codex" }
        guard let executable = executable ?? candidates.first(where: { fm.isExecutableFile(atPath: $0) }).map({ URL(fileURLWithPath: $0) }) else { return nil }
        let scratch = fm.temporaryDirectory.appendingPathComponent("UsageDashboard-Codex-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: scratch, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        } catch { return nil }
        defer { try? fm.removeItem(at: scratch) }
        let output = scratch.appendingPathComponent("rpc")
        guard fm.createFile(atPath: output.path, contents: nil, attributes: [.posixPermissions: 0o600]),
              let outputHandle = try? FileHandle(forWritingTo: output) else { return nil }

        let input = Pipe()
        guard fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else { return nil }
        let process = Process()
        process.executableURL = executable
        process.arguments = ["app-server"]
        process.currentDirectoryURL = scratch
        process.standardInput = input
        process.standardOutput = outputHandle
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        defer {
            try? input.fileHandleForWriting.close()
            if process.isRunning { process.terminate() }
            try? outputHandle.close()
        }

        func send(_ command: String) -> Bool {
            guard process.isRunning else { return false }
            do {
                try input.fileHandleForWriting.write(contentsOf: Data((command + "\n").utf8))
                return true
            } catch { return false }
        }

        let deadline = DispatchTime.now() + timeout
        func response(_ id: Int) -> [String: Any]? {
            while DispatchTime.now() < deadline {
                guard let size = try? fm.attributesOfItem(atPath: output.path)[.size] as? NSNumber,
                      size.intValue <= 1_048_576,
                      let data = try? Data(contentsOf: output) else { return nil }
                for line in data.split(separator: 10, omittingEmptySubsequences: true) {
                    if let message = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                       message["id"] as? Int == id {
                        return message["result"] as? [String: Any]
                    }
                }
                guard process.isRunning else { return nil }
                Thread.sleep(forTimeInterval: 0.05)
            }
            return nil
        }

        guard send(#"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"usage_dashboard","title":"Usage Dashboard","version":"1"},"capabilities":{"experimentalApi":false}}}"#),
              response(1) != nil,
              send(#"{"method":"initialized"}"#),
              send(#"{"id":2,"method":"account/rateLimits/read"}"#),
              let result = response(2) else { return nil }
        return decode(result)
    }

    static func decode(_ result: [String: Any], observedAt: Date = Date()) -> ProviderQuotaReadings? {
        let mapped = (result["rateLimitsByLimitId"] as? [String: Any])?["codex"] as? [String: Any]
        guard let slot = mapped ?? result["rateLimits"] as? [String: Any],
              slot["limitId"] == nil || slot["limitId"] is NSNull || (slot["limitId"] as? String) == "codex" else { return nil }
        var raw: [String: Any] = ["limit_id": "codex"]
        for key in ["primary", "secondary"] {
            guard let window = slot[key] as? [String: Any],
                  let used = window["usedPercent"], let minutes = window["windowDurationMins"],
                  let resets = window["resetsAt"] else { continue }
            raw[key] = ["used_percent": used, "window_minutes": minutes, "resets_at": resets]
        }
        var result = ProviderQuotaDecoder.codex(["rate_limits": raw], observedAt: observedAt)
        if result.fiveHour?.isCurrent(at: observedAt, maxAge: maxAge) == false { result.fiveHour = nil }
        if result.sevenDay?.isCurrent(at: observedAt, maxAge: maxAge) == false { result.sevenDay = nil }
        return result.fiveHour != nil || result.sevenDay != nil ? result : nil
    }
}
