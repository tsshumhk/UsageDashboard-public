import Foundation

enum AntigravityQuotaCheck: Sendable {
    case success(AntigravityOfficialQuotas)
    case cliMissing
    case unavailable

    static func fetch() -> Self {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let environment = ProcessInfo.processInfo.environment
        let candidates = [home.appendingPathComponent(".local/bin/agy").path,
                          "/opt/homebrew/bin/agy", "/usr/local/bin/agy"] +
            (environment["PATH"] ?? "").split(separator: ":")
                .filter { $0.hasPrefix("/") }
                .map { String($0) + "/agy" }
        guard let executable = candidates.first(where: { fm.isExecutableFile(atPath: $0) }) else {
            return .cliMissing
        }
        let scratch = fm.temporaryDirectory.appendingPathComponent("UsageDashboard-quota-\(UUID().uuidString)", isDirectory: true)
        do {
            try fm.createDirectory(at: scratch, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        } catch { return .unavailable }
        defer { try? fm.removeItem(at: scratch) }
        let output = scratch.appendingPathComponent("quota.json")
        guard fm.createFile(atPath: output.path, contents: nil, attributes: [.posixPermissions: 0o600]),
              let handle = try? FileHandle(forUpdating: output) else { return .unavailable }
        defer { try? handle.close() }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = ["usage", "--json"]
        process.currentDirectoryURL = scratch
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = handle
        process.standardError = FileHandle.nullDevice
        let finished = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in finished.signal() }
        do { try process.run() } catch { return .unavailable }
        guard finished.wait(timeout: .now() + 35) == .success else {
            if process.isRunning { process.terminate() }
            return .unavailable
        }
        guard process.terminationStatus == 0,
              let bytes = try? fm.attributesOfItem(atPath: output.path)[.size] as? NSNumber,
              bytes.intValue <= 1_048_576,
              let data = try? Data(contentsOf: output),
              let readings = ProviderQuotaDecoder.antigravity(data, observedAt: Date()) else {
            return .unavailable
        }
        return .success(readings)
    }
}
