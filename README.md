# Menu Bar Ejector

A tiny macOS menu bar app that ejects all your external drives with one click. The eject icon only appears when an external drive is actually mounted, so it stays out of your way the rest of the time.

![menu bar eject icon](https://img.shields.io/badge/macOS-12%2B-black?logo=apple)

## Why do you need this?

I work plugged into external drives (a backup disk, scratch storage), then constantly need to grab the laptop and go: close the lid, walk out, work mobile. macOS does not make "safely disconnect everything right now" a one-step action. You either drag each volume to the Trash, click the little eject arrow in every Finder sidebar, or risk yanking the cable and getting the dreaded "Disk Not Ejected Properly" warning (and possible filesystem corruption on the drive).

This app turns that into a single click in the menu bar:

1. See the eject icon (it is only there when a drive is mounted).
2. Click it, choose **Eject All External Drives**.
3. Everything unmounts, you get a confirmation notification, the icon disappears.
4. Pull the cables and go.

That is the whole point: zero-friction "unplug and leave" so taking the laptop mobile or letting it sleep on battery is instant and safe.

## What it does

- Lives in the menu bar as a real, persistent status item (it survives logout and reboot via a LaunchAgent).
- Only shows the icon while at least one ejectable external drive is mounted. Plug a drive in, the icon appears; eject it, the icon goes away.
- Ejects every external drive at once and posts a notification listing what was ejected (or what failed).
- Ignores internal volumes, network shares, the system disk, and Xcode simulator disk images, so it never offers to eject something you did not mean.

### Why not just AppleScript?

The original version of this was a one-line AppleScript (`eject (every disk whose ejectable is true...)`). The problem: **pure AppleScript cannot create a persistent menu bar item.** Anything it puts in the menu bar is the transient script-runner indicator that vanishes the moment the script finishes, so it is never "sticky." A real, always-available menu bar control needs an `NSStatusItem`, which is why this is a small native Swift app instead. The original script is kept in the repo as `eject_all_disks.applescript` for reference.

A second gotcha worth knowing: macOS reports USB and Thunderbolt hard drives as `volumeIsEjectable = false` (that flag really means *removable media* like an SD card or DVD). So detection here keys on "mounted under `/Volumes`, local, not internal" instead of the misleading ejectable flag.

## Install

Requires macOS 12+ and the Xcode command line tools (for `swiftc`). No Xcode project, no dependencies.

```bash
git clone https://github.com/tatsuikeda/menubar-ejector.git
cd menubar-ejector
./build.sh
```

`build.sh` compiles `EjectAll.swift`, assembles `EjectAll.app` (ad-hoc signed, no Dock icon), installs a LaunchAgent at `~/Library/LaunchAgents/com.tatsu.ejectall.plist`, and starts it. The eject icon shows up as soon as an external drive is mounted.

On first run macOS may ask permission to send notifications and to control Finder; approve both.

## Uninstall

```bash
launchctl unload ~/Library/LaunchAgents/com.tatsu.ejectall.plist
rm ~/Library/LaunchAgents/com.tatsu.ejectall.plist
rm -rf EjectAll.app
```

## How it works

- `EjectAll.swift`: the menu bar app. Creates the `NSStatusItem` on demand, watches `NSWorkspace` mount/unmount notifications to show and hide itself, and ejects via `NSWorkspace.unmountAndEjectDevice`.
- `build.sh`: compile, bundle, sign, and install the LaunchAgent. Idempotent, so re-run it after any edit.
- `eject_all_disks.applescript`: the original AppleScript, kept for reference.

## License

MIT. See [LICENSE](LICENSE).


## About the author

Built by Tatsu Ikeda of [Tech Health Ventures](https://techhealthventures.com), an AI, IT and engineering consultancy in Boston. More free tools are listed at [techhealthventures.com/open-source](https://techhealthventures.com/open-source).
