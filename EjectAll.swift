import Cocoa

// Sticky menu-bar app: replaces the non-persistent AppleScript "menu item".
// Lives in the menu bar as an NSStatusItem (LSUIElement, no Dock icon).
// The icon is only shown while at least one external drive is mounted;
// it disappears when the last one is ejected or unmounted.
//
// Built with MainActor default isolation (see build.sh): everything here is
// main-actor UI code except the volume scan and the eject work, which are
// explicitly nonisolated so ejecting never freezes the menu bar.

struct Volume: Sendable {
    let url: URL
    let name: String
}

/// External drives the user would eject. The `volumeIsEjectable` flag is
/// unreliable: USB/Thunderbolt hard drives report it as false, while Xcode
/// simulator disk images report it as true. So instead we key on: a real
/// mount under /Volumes that is local (not a network share) and not internal.
nonisolated func externalVolumes() -> [Volume] {
    let keys: Set<URLResourceKey> = [.volumeIsLocalKey, .volumeIsInternalKey,
                                     .volumeIsRootFileSystemKey, .volumeLocalizedNameKey]
    let urls = FileManager.default.mountedVolumeURLs(
        includingResourceValuesForKeys: Array(keys),
        options: [.skipHiddenVolumes]) ?? []
    return urls.compactMap { url in
        guard let rv = try? url.resourceValues(forKeys: keys),
              rv.volumeIsLocal ?? false,
              !(rv.volumeIsInternal ?? false),          // nil: treat as external
              !(rv.volumeIsRootFileSystem ?? false),
              url.path.hasPrefix("/Volumes/") else { return nil }
        return Volume(url: url, name: rv.volumeLocalizedName ?? url.lastPathComponent)
    }
}

/// Eject every external volume. Runs off the main thread (NSWorkspace documents
/// unmountAndEjectDevice as safe from any thread).
///
/// Several volumes can live on one physical disk (partitions, RAID sets such as
/// a Pegasus with two volumes). Ejecting the first takes the whole device away,
/// so later calls for its siblings throw even though nothing went wrong. A
/// failure therefore only counts if the volume is still mounted afterwards.
nonisolated func ejectAll(_ volumes: [Volume]) -> (ejected: [String], failed: [String]) {
    var ejected: [String] = [], failed: [String] = []
    for vol in volumes {
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: vol.url)
            ejected.append(vol.name)
        } catch {
            let stillMounted = externalVolumes().contains { $0.url.path == vol.url.path }
            if stillMounted { failed.append(vol.name) } else { ejected.append(vol.name) }
        }
    }
    return (ejected, failed)
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var ejecting = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        let nc = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification,
                     NSWorkspace.didUnmountNotification,
                     NSWorkspace.didRenameVolumeNotification] {
            nc.addObserver(self, selector: #selector(volumesChanged), name: name, object: nil)
        }
        refreshVisibility()
    }

    /// Create the status item if a drive is mounted, remove it otherwise.
    private func refreshVisibility() {
        let hasDrive = !externalVolumes().isEmpty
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
        let eject = NSMenuItem(title: "Eject All External Drives",
                               action: #selector(ejectAllClicked), keyEquivalent: "e")
        eject.target = self
        menu.addItem(eject)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Ejector",
                                action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    @objc private func volumesChanged() {
        // Unmount completes slightly after the notification; recheck shortly after.
        Task {
            try? await Task.sleep(nanoseconds: 300_000_000)   // Duration API needs macOS 13
            refreshVisibility()
        }
    }

    @objc private func ejectAllClicked() {
        guard !ejecting else { return }
        ejecting = true
        statusItem?.button?.appearsDisabled = true
        let volumes = externalVolumes()
        Task {
            let result = await Task.detached(priority: .userInitiated) { ejectAll(volumes) }.value
            ejecting = false
            statusItem?.button?.appearsDisabled = false
            refreshVisibility()     // hide the icon once the last drive is gone
            report(result)
        }
    }

    private func report(_ r: (ejected: [String], failed: [String])) {
        if !r.failed.isEmpty {
            var msg = "Could not eject: " + r.failed.joined(separator: ", ") + "."
            if !r.ejected.isEmpty { msg += " Ejected: " + r.ejected.joined(separator: ", ") + "." }
            notify(msg)
        } else if r.ejected.isEmpty {
            notify("No external drives to eject.")
        } else {
            notify("Successfully ejected: " + r.ejected.joined(separator: ", ") + ".")
        }
    }

    private func notify(_ message: String) {
        // `display notification` needs no notification entitlement or signing identity.
        let escaped = message
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        NSAppleScript(source: "display notification \"\(escaped)\" with title \"Ejector\"")?
            .executeAndReturnError(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu-bar only, no Dock icon
app.run()
