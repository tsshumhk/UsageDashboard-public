import AppKit
import SwiftUI

@MainActor
final class MenuBarController: NSObject {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var store: TelemetryStore?
    private var onOpenHub: (() -> Void)?

    func setup(store: TelemetryStore, onOpenHub: @escaping () -> Void) {
        if self.statusItem != nil {
            self.store = store
            self.onOpenHub = onOpenHub
            updateStatusImage()
            return
        }

        self.store = store
        self.onOpenHub = onOpenHub

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.imageScaling = .scaleNone
            button.target = self
            button.action = #selector(togglePopover(_:))
        }
        self.statusItem = item

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        pop.appearance = NSAppearance(named: .darkAqua)
        pop.contentViewController = NSHostingController(
            rootView: MenuBarPopoverView(
                store: store,
                onOpenHub: { [weak self] in
                    self?.popover?.performClose(nil)
                    self?.onOpenHub?()
                }
            )
        )
        self.popover = pop

        store.onTelemetryUpdated = { [weak self] in
            Task { @MainActor [weak self] in
                self?.updateStatusImage()
            }
        }

        updateStatusImage()
    }

    func updateStatusImage() {
        guard let store, let button = statusItem?.button else { return }
        let rendered = MenuBarStatusRenderer.render(from: store)
        button.image = rendered.image
        let codex = store.quotaSnapshot(for: .codex)
        button.toolTip = "Codex · \(codex.statusLabel)"
        statusItem?.length = rendered.size.width + 6
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button, let popover else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            updateStatusImage()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
