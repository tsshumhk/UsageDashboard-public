import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = TelemetryStore()
    private let miniModeController = FloatingPillController()
    private let menuBarController = MenuBarController()
    private var openDashboardWindow: (() -> Void)?

    func setDashboardWindowAction(_ action: OpenWindowAction) {
        openDashboardWindow = { action(id: "hub") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Login restoration can launch the app without ever showing the dashboard.
        menuBarController.setup(store: store, onOpenHub: { [weak self] in
            self?.openDashboard()
        })
        store.onPillVisibilityChanged = { [weak self] visible in
            self?.syncMiniMode(visible: visible)
        }
        syncMiniMode(visible: store.isFloatingPillVisible)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Mini Mode is a window too; Dock clicks must still open the dashboard.
        guard openDashboardWindow != nil else { return true }
        openDashboard()
        return false
    }

    private func openDashboard() {
        NSApp.activate(ignoringOtherApps: true)
        openDashboardWindow?()
    }

    private func syncMiniMode(visible: Bool) {
        miniModeController.syncVisibility(visible: visible, store: store, onOpenHub: { [weak self] in
            self?.openDashboard()
        })
    }
}

@main
struct UsageDashboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        // Make this action available even when no dashboard view has appeared.
        let _ = appDelegate.setDashboardWindowAction(openWindow)
        Window("USAGE DASHBOARD", id: "hub") {
            TelemetryHubView(store: appDelegate.store)
        }
        .defaultSize(width: 1220, height: 840)
    }
}
