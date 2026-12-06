import AppKit
import EbbCore

@MainActor
final class EbbMenuBarController: NSObject, NSMenuDelegate {
    private weak var store: EbbStore?
    private var item: NSStatusItem?
    private let preferences: UserDefaults

    init(store: EbbStore, preferences: UserDefaults = .standard) {
        self.store = store
        self.preferences = preferences
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(preferencesChanged), name: UserDefaults.didChangeNotification, object: nil)
        preferencesChanged()
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    func invalidate() {
        if let item { NSStatusBar.system.removeStatusItem(item) }
        item = nil
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func preferencesChanged() {
        let enabled = preferences.object(forKey: "showMenuBar") as? Bool ?? true
        if !enabled {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            return
        }
        guard item == nil else { return }
        let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = EbbBrandMark.image(size: 18)
        status.button?.toolTip = "ebb · storage and app cleanup"
        status.button?.setAccessibilityLabel("ebb")
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        item = status
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let store else { return }
        menu.removeAllItems()
        add("Open ebb", action: #selector(openWorkspace), to: menu)
        if let last = store.status?.last {
            let summary = NSMenuItem(title: "\(DiskFormat.bytes(last.free)) available at last scan", action: nil, keyEquivalent: "")
            summary.isEnabled = false
            menu.addItem(summary)
            let time = NSMenuItem(title: DiskFormat.scanTime(last.time), action: nil, keyEquivalent: "")
            time.isEnabled = false
            menu.addItem(time)
        }
        menu.addItem(.separator())
        add("Review cleanup", action: #selector(reviewCleanup), to: menu)
        add("Remove an app…", action: #selector(openApps), to: menu)
        if store.supportsAppObservation {
            add(store.removedApps.count > 0 ? "Left behind files · \(store.removedApps.count)" : "Left behind files", action: #selector(openLeftBehind), to: menu)
        }
        add("Find large files", action: #selector(largeFiles), to: menu)
        menu.addItem(.separator())
        if store.scanRunning {
            add("Stop scan", action: #selector(stopScan), to: menu, enabled: store.busyAction == nil)
        } else {
            add(store.savedLocationNeedsChoice ? "Choose scan location…" : "Scan every folder", action: #selector(fullScan), to: menu, enabled: store.client != nil && !store.working)
            if !store.savedLocationNeedsChoice {
                add("Check for changes", action: #selector(checkChanges), to: menu, enabled: store.client != nil && store.status?.last != nil && !store.working)
            }
        }
        menu.addItem(.separator())
        add("Quit ebb", action: #selector(quit), to: menu)
    }

    private func add(_ title: String, action: Selector, to menu: NSMenu, enabled: Bool = true) {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        entry.isEnabled = enabled
        menu.addItem(entry)
        menu.autoenablesItems = false
    }

    @objc private func openWorkspace() { store?.activateWorkspace() }
    @objc private func reviewCleanup() { store?.showCleanup(); openWorkspace() }
    @objc private func openApps() { store?.showAppsPage(.library); openWorkspace() }
    @objc private func openLeftBehind() { store?.showAppsPage(.leftovers); openWorkspace() }
    @objc private func largeFiles() { store?.showLargeFiles(); openWorkspace() }
    @objc private func fullScan() { openWorkspace(); Task { [weak store] in await store?.scanCurrentLocation() } }
    @objc private func checkChanges() { openWorkspace(); Task { [weak store] in await store?.scanSavedLocation(full: false) } }
    @objc private func stopScan() { Task { [weak store] in await store?.stopScan() } }
    @objc private func quit() { NSApp.terminate(nil) }
}
