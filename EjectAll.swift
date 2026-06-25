import Cocoa

// Sticky menu-bar app: replaces the non-persistent AppleScript "menu item".
// Lives in the menu bar as an NSStatusItem (LSUIElement, no Dock icon),
// reproducing the original eject_all_disks.applescript behaviour on click.
// The icon is only shown while at least one ejectable external drive is
// mounted; it disappears when the last one is ejected/unmounted.

final class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Show/hide the icon in response to drives mounting and unmounting.
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification,
                     NSWorkspace.didUnmountNotification,
                     NSWorkspace.didRenameVolumeNotification] {
            nc.addObserver(self, selector: #selector(volumesChanged),
                           name: name, object: nil)
        }
        refreshVisibility()
    }

    /// Create the status item if a drive is mounted, remove it otherwise.
    private func refreshVisibility() {
        let hasDrive = !ejectableVolumes().isEmpty
        if hasDrive && statusItem == nil {
            showItem()
        } else if !hasDrive, let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    private func showItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "eject.fill",
                                   accessibilityDescription: "Eject all external drives")
            button.image?.isTemplate = true
            button.toolTip = "Eject all external drives"
        }
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Eject All External Drives",
                                action: #selector(ejectAll), keyEquivalent: "e"))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Ejector",
                                action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    @objc private func volumesChanged() {
        // Unmount completes slightly after the click returns; recheck shortly after.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.refreshVisibility()
        }
    }

    /// External drives the user would eject. The `volumeIsEjectable` flag is
    /// unreliable — USB/Thunderbolt hard drives report it as false, while Xcode
    /// simulator disk images report it as true. So instead we key on: a real
    /// mount under /Volumes that is local (not a network share) and not internal.
    private func ejectableVolumes() -> [(url: URL, name: String)] {
        let keys: Set<URLResourceKey> = [.volumeIsLocalKey, .volumeIsInternalKey,
                                         .volumeIsRootFileSystemKey, .volumeLocalizedNameKey]
        let vols = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Array(keys),
            options: [.skipHiddenVolumes]) ?? []
        var result: [(URL, String)] = []
        for url in vols {
            guard let rv = try? url.resourceValues(forKeys: keys) else { continue }
            let isLocal = rv.volumeIsLocal ?? false
            let isInternal = rv.volumeIsInternal ?? false        // nil → treat as external
            let isRoot = rv.volumeIsRootFileSystem ?? false
            let underVolumes = url.path.hasPrefix("/Volumes/")
            guard isLocal, !isInternal, !isRoot, underVolumes else { continue }
            result.append((url, rv.volumeLocalizedName ?? url.lastPathComponent))
        }
        return result
    }

    @objc func ejectAll() {
        var ejected: [String] = []
        var failures: [String] = []

        for vol in ejectableVolumes() {
            do {
                try NSWorkspace.shared.unmountAndEjectDevice(at: vol.url)
                ejected.append(vol.name)
            } catch {
                failures.append(vol.name)
            }
        }

        refreshVisibility() // hide the icon once the last drive is gone

        if failures.isEmpty {
            let msg = ejected.isEmpty
                ? "No external drives to eject."
                : "Successfully ejected: " + ejected.joined(separator: ", ") + "."
            notify(msg)
        } else {
            notify("Could not eject: " + failures.joined(separator: ", ") + ".")
        }
    }

    private func notify(_ message: String) {
        // Reuse the original notification UX via `display notification`.
        let escaped = message.replacingOccurrences(of: "\"", with: "\\\"")
        let src = "display notification \"\(escaped)\" with title \"Ejector\""
        if let script = NSAppleScript(source: src) {
            var err: NSDictionary?
            script.executeAndReturnError(&err)
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu-bar only, no Dock icon
app.run()
