import Foundation

@main
struct VerifyMiniMode {
    @MainActor
    static func main() {
        let key = "telemetry.floatingPill"
        let suite = "UsageDashboard.MiniModeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        func launch() -> TelemetryStore {
            TelemetryStore(defaults: UserDefaults(suiteName: suite)!, startRefreshing: false)
        }

        precondition(launch().isFloatingPillVisible, "First launch should retain the existing default")
        defaults.set(false, forKey: key)
        defaults.set(7.8, forKey: "telemetry.hkdPerUSD")
        let first = launch()
        precondition(!first.isFloatingPillVisible, "Saved OFF must survive loading unrelated preferences")

        var events: [Bool] = []
        first.onPillVisibilityChanged = { events.append($0) }
        first.isFloatingPillVisible = true
        first.isFloatingPillVisible = true
        precondition(events == [true], "Only actual changes notify the panel")
        let second = launch()
        precondition(second.isFloatingPillVisible, "Save ON immediately and restore it")
        second.isFloatingPillVisible = false
        precondition(!launch().isFloatingPillVisible, "Save OFF immediately and restore it")
        print("Mini Mode preferences passed")
    }
}
