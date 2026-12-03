# Low RAM Monitor

**Memory usage in your macOS menu bar, in ~10 MB of RAM.**

Shows used memory (e.g. `9.8/16 GB`) next to the clock, updated every 2 seconds. Click it for the full breakdown, the heaviest processes, and a one-click way to quit the app that is eating your RAM.

| | RAM |
|---|---|
| **Low RAM Monitor** | **~9–11 MB** |

## Features

- 📊 Used memory in the menu bar, computed like Activity Monitor (app + wired + compressed)
- 🟠 Turns orange above 75%, red above 90% or with more than 4 GB of swap
- 🔍 Menu with App / Wired / Compressed / File cache / Swap, plus the 8 heaviest processes (helpers grouped under their app, e.g. all Chrome processes together)
- ❌ **"Quit an app"** submenu: regular apps sorted by memory, quit gracefully like ⌘Q after a confirmation (Finder, Terminal and Claude are never listed)
- 🔔 One notification when swap goes above 5 GB (re-armed when it drops below 4 GB)
- 🪶 Menu bar only, no Dock icon, zero dependencies, one Swift file

## How it stays light

- **Pure AppKit** (`NSStatusItem` + `NSMenu`), no SwiftUI.
- Memory numbers come from `host_statistics64` and `vm.swapusage`: two system calls every 2 s.
- The process list is built **only when you open the menu** and freed when it closes.

## Download

Prefer not to build it? Download `MiniRAM.zip` from the [latest release](https://github.com/GiuseppeSavoia/low-ram-monitor/releases/latest), unzip it and move `MiniRAM.app` to Applications.

The app is not notarized by Apple, so the first time macOS blocks it: open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. Building from source (below) avoids this.

## Install

Requires macOS 13+ on Apple Silicon and the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/GiuseppeSavoia/low-ram-monitor.git
cd low-ram-monitor
./build.sh
open build/MiniRAM.app
```

To start it at login: System Settings → General → Login Items → add `MiniRAM.app`.

The interface is in Italian.

## See also

- [Low RAM Clip](https://github.com/GiuseppeSavoia/low-ram-clip) · [Low RAM Awake](https://github.com/GiuseppeSavoia/low-ram-awake) · [Low RAM Note](https://github.com/GiuseppeSavoia/low-ram-note) · [Low RAM X](https://github.com/GiuseppeSavoia/low-ram-x)

## License

MIT
