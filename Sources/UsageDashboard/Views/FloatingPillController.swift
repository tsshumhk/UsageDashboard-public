import AppKit
import SwiftUI

@MainActor
final class FloatingPillController {
    private var panel: NSPanel?
    private let originKey = "telemetry.pill.origin"

    func syncVisibility(visible: Bool, store: TelemetryStore, onOpenHub: @escaping () -> Void) {
        if visible {
            show(store: store, onOpenHub: onOpenHub)
        } else {
            panel?.orderOut(nil)
        }
    }

    private func show(store: TelemetryStore, onOpenHub: @escaping () -> Void) {
        if let existing = panel {
            existing.orderFrontRegardless()
            return
        }

        let contentView = FloatingPillView(store: store, onOpenHub: onOpenHub)
        let hosting = NSHostingView(rootView: contentView)
        let fitting = hosting.fittingSize

        let newPanel = NSPanel(
            contentRect: NSRect(origin: .zero, size: fitting),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        newPanel.isFloatingPanel = true
        newPanel.level = .floating
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        newPanel.backgroundColor = .clear
        newPanel.isOpaque = false
        newPanel.hasShadow = false
        newPanel.isMovableByWindowBackground = true
        newPanel.hidesOnDeactivate = false
        newPanel.contentView = hosting

        if let saved = UserDefaults.standard.string(forKey: originKey) {
            let pt = NSPointFromString(saved)
            newPanel.setFrameOrigin(pt)
        } else if let screen = NSScreen.main {
            let visibleFrame = screen.visibleFrame
            let origin = NSPoint(
                x: visibleFrame.maxX - fitting.width - 28,
                y: visibleFrame.maxY - fitting.height - 20
            )
            newPanel.setFrameOrigin(origin)
        }

        NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: newPanel,
            queue: .main
        ) { [weak self, weak newPanel] _ in
            Task { @MainActor [weak self, weak newPanel] in
                guard let self, let win = newPanel else { return }
                UserDefaults.standard.set(NSStringFromPoint(win.frame.origin), forKey: self.originKey)
            }
        }

        self.panel = newPanel
        newPanel.orderFrontRegardless()
    }
}
