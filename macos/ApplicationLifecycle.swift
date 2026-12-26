import AppKit
import Combine

@MainActor
final class PulseApplicationDelegate: NSObject, NSApplicationDelegate {
    var reopen: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let file=Bundle.main.object(forInfoDictionaryKey:"CFBundleIconFile") as? String,
           let resources=Bundle.main.resourceURL,
           let icon=NSImage(contentsOf:resources.appendingPathComponent(file)) {
            NSApp.applicationIconImage=icon
        }
        Self.applyDockVisibility(UserDefaults.standard.object(forKey:"showInDock") as? Bool ?? true)
    }

    static func activationPolicy(showInDock:Bool) -> NSApplication.ActivationPolicy {
        showInDock ? .regular:.accessory
    }

    static func applyDockVisibility(_ visible:Bool) {
        NSApp.setActivationPolicy(activationPolicy(showInDock:visible))
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        reopen?()
        return false
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu=NSMenu()
        let show=NSMenuItem(title:L("打开 Codex Pulse", "Open Codex Pulse"),action:#selector(showWindow),keyEquivalent:"")
        show.target=self
        menu.addItem(show)
        let hide=NSMenuItem(title:L("隐藏 Codex Pulse", "Hide Codex Pulse"),action:#selector(NSApplication.hide(_:)),keyEquivalent:"")
        hide.target=sender
        menu.addItem(hide)
        return menu
    }

    @objc private func showWindow() {reopen?()}
}

/// Launch Services can deliver a foreground launch without presenting the
/// first SwiftUI Window. Only recover during the first launch transaction.
/// A user closing or minimizing the window must never cause it to reopen.
@MainActor final class InitialWindowGate: ObservableObject {
    private var armed = false
    private var appeared = false
    private var checked = false

    func didPresent() { appeared = true }

    func schedule(open: @escaping @MainActor () -> Void) {
        guard !armed, !appeared else { return }
        armed = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            let existing = NSApp.windows.contains { $0.canBecomeMain && ($0.isVisible || $0.isMiniaturized) }
            if self.shouldOpen(hasWindow: existing, hidden: NSApp.isHidden) { open() }
        }
    }

    func shouldOpen(hasWindow: Bool, hidden: Bool) -> Bool {
        guard !checked else { return false }
        checked = true
        return !appeared && !hasWindow && !hidden
    }
}
