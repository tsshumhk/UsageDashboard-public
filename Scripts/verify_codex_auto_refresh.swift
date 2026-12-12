import AppKit
import Foundation
import SwiftUI
import Vision

@main
struct VerifyCodexAutoRefresh {
    @MainActor
    static func main() throws {
        let fm = FileManager.default
        let workspace = fm.temporaryDirectory.appendingPathComponent("UsageDashboard-FakeCodex-\(UUID().uuidString)")
        try fm.createDirectory(at: workspace, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: workspace) }
        let codexHome = workspace.appendingPathComponent("codex-home")
        let sessions = codexHome.appendingPathComponent("sessions")
        try fm.createDirectory(at: sessions, withIntermediateDirectories: true)
        setenv("CODEX_HOME", codexHome.path, 1)
        let suite = "UsageDashboard.CodexAutoRefreshTest.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(workspace.path, forKey: "telemetry.path.antigravity")
        defaults.set(workspace.path, forKey: "telemetry.path.geminiCLI")
        defaults.set(sessions.path, forKey: "telemetry.path.codex")
        defaults.set(false, forKey: "telemetry.floatingPill")
        defaults.set(true, forKey: "telemetry.autoRefresh")

        let fake = workspace.appendingPathComponent("codex")
        let marker = workspace.appendingPathComponent("polls")
        try """
        #!/bin/sh
        [ "$1" = app-server ] || exit 2
        IFS= read -r first || exit 3
        case "$first" in *'"method":"initialize"'*) ;; *) exit 4 ;; esac
        printf '%s\\n' '{"id":1,"result":{"userAgent":"fixture"}}'
        IFS= read -r second || exit 5
        case "$second" in *'"method":"initialized"'*) ;; *) exit 6 ;; esac
        IFS= read -r third || exit 7
        case "$third" in *'"method":"account/rateLimits/read"'*) ;; *) exit 8 ;; esac
        marker='\(marker.path)'
        n=0
        if [ -f "$marker" ]; then IFS= read -r n < "$marker"; fi
        n=$((n + 1))
        printf '%s\\n' "$n" > "$marker"
        case "$n" in 1) used=10; weekly=41 ;; 2) used=36; weekly=59 ;; *) exit 9 ;; esac
        reset=$(($(date +%s) + 4))
        printf '{"id":2,"result":{"rateLimits":{"limitId":"codex","primary":{"usedPercent":%s,"windowDurationMins":300,"resetsAt":%s},"secondary":{"usedPercent":%s,"windowDurationMins":10080,"resetsAt":%s}}}}\\n' "$used" "$reset" "$weekly" "$reset"
        """.write(to: fake, atomically: true, encoding: .utf8)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: fake.path)

        // Same scheduler and view as the app, with only shorter test intervals.
        let store = TelemetryStore(
            defaults: defaults,
            codexQuotaFetch: { CodexQuotaCheck.fetch(executable: fake, timeout: 1) },
            codexQuotaPollInterval: 1.2,
            refreshInterval: 0.1
        )

        func wait(_ timeout: TimeInterval, for predicate: () -> Bool) -> Bool {
            let until = Date().addingTimeInterval(timeout)
            while !predicate(), Date() < until {
                RunLoop.main.run(until: Date().addingTimeInterval(0.01))
            }
            return predicate()
        }

        func readObservations<V: View>(_ view: V) throws -> [(String, CGRect)] {
            let renderer = ImageRenderer(content: view)
            renderer.scale = 4
            guard let image = renderer.cgImage else { return [] }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(cgImage: image).perform([request])
            return (request.results ?? []).compactMap { item in
                guard let text = item.topCandidates(1).first?.string else { return nil }
                return (text.replacingOccurrences(of: " ", with: ""), item.boundingBox)
            }
        }

        func readView<V: View>(_ view: V) throws -> String {
            try readObservations(view).map { $0.0 }.joined(separator: " ")
        }

        func verifyMini(_ percent: Int) throws {
            let content = FloatingPillView(store: store, onOpenHub: {})
            let text = try readView(content)
            precondition(text.contains("\(percent)%"), "Expected Mini Mode Codex percentage \(percent), rendered: \(text)")
        }

        precondition(wait(2) { store.quotaSnapshot(for: .codex).remaining5hPercent == 90 }, "Startup poll missed")
        precondition(store.quotaSnapshot(for: .codex).statusLabel == "CODEX LIVE")
        try verifyMini(90)

        // Nothing calls refreshNow or sends mouse/keyboard input.
        precondition(wait(3) { store.quotaSnapshot(for: .codex).remaining5hPercent == 64 }, "Automatic second poll missed")
        precondition(store.quotaSnapshot(for: .codex).statusLabel == "CODEX LIVE")
        try verifyMini(64)
        let live = store.quotaSnapshot(for: .codex)
        precondition(live.remaining7dPercent == 41)
        let menu = MenuBarStatusRenderer.render(from: store)
        precondition(menu.size.width > 0 && menu.image.isValid)

        let card = AgentDeckCard(provider: .codex, snapshot: live, cost24hUSD: 0, formattedCost: "$0", isSelected: true, onTap: {})
            .frame(width: 270).padding().background(TelemetryTheme.bgSurface)
        let row = AgentDeckListRow(provider: .codex, snapshot: live, formattedCost: "$0", isSelected: true, onTap: {})
            .frame(width: 920).padding().background(TelemetryTheme.bgSurface)
        let detailLive = RollingQuotaDetailStrip(provider: .codex, snapshot: live, includeCached: false, onCalibrate: {})
            .frame(width: 700).padding().background(TelemetryTheme.bgSurface)
        let popover = MenuBarPopoverView(store: store, onOpenHub: {}).quotaCard(for: .codex)
            .frame(width: 560).padding().background(TelemetryTheme.bgSurface)
        for (name, observations) in try [
            ("Hub card", readObservations(card)), ("Comparison row", readObservations(row)),
            ("Detail", readObservations(detailLive)), ("Popover", readObservations(popover))
        ] {
            let short = observations.filter { $0.0.contains("64%") }.max { $0.1.midY < $1.1.midY }
            let long = observations.filter { $0.0.contains("41%") }.max { $0.1.midY < $1.1.midY }
            guard let short, let long else {
                preconditionFailure("\(name) is missing a distinct window: \(observations.map { $0.0 })")
            }
            if short.0 == long.0 {
                precondition(short.0.range(of: "64%")!.lowerBound < short.0.range(of: "41%")!.lowerBound)
            } else if abs(short.1.midY - long.1.midY) < 0.09 {
                precondition(short.1.midX < long.1.midX, "\(name) displays 7D before 5H")
            } else {
                precondition(short.1.midY > long.1.midY, "\(name) displays 7D above 5H")
            }
            print("\(name): 5H 64% before 7D 41%")
        }

        precondition(wait(9) { store.quotaSnapshot(for: .codex).statusLabel == "ESTIMATE" }, "Expired snapshot remained official")
        let snap = store.quotaSnapshot(for: .codex)
        precondition(snap.official7d == nil && snap.official5h == nil)
        let detail = RollingQuotaDetailStrip(provider: .codex, snapshot: snap, includeCached: false, onCalibrate: {})
            .frame(width: 700).padding().background(TelemetryTheme.bgSurface)
        let rendered = try readView(detail).lowercased()
        precondition(rendered.contains("weeklyestimatefromlocallogs"), "Estimate label missing in native detail: \(rendered)")
        store.autoRefreshEnabled = false
        print("Native Mini Mode 5H updated 90% -> 64% without Refresh; expired native detail says weekly estimate from local logs.")
    }
}
