import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    var onReopen: (() -> Void)?

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            onReopen?()
        }
        return true
    }
}

@main
struct UsageDashboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = TelemetryStore()
    @State private var pillController = FloatingPillController()
    @State private var menuBarController = MenuBarController()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("USAGE DASHBOARD", id: "hub") {
            TelemetryHubView(store: store)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)
                    appDelegate.onReopen = {
                        openTelemetryHub()
                    }
                    bindAndSyncFloatingPill()
                    menuBarController.setup(store: store, onOpenHub: openTelemetryHub)
                }
        }
        .defaultSize(width: 1220, height: 840)
    }

    private func openTelemetryHub() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        openWindow(id: "hub")
    }

    private func bindAndSyncFloatingPill() {
        store.onPillVisibilityChanged = { _ in
            Task { @MainActor in
                syncFloatingPill()
            }
        }
        syncFloatingPill()
    }

    private func syncFloatingPill() {
        pillController.syncVisibility(
            visible: store.isFloatingPillVisible,
            store: store,
            onOpenHub: openTelemetryHub
        )
    }
}
