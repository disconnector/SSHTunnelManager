# SSH Tunnel Manager

macOS menu bar app (SwiftUI + AppKit) that manages SSH local port-forwarding tunnels via `autossh` through a bastion host.

## Build & Run

```bash
cd SSHTunnelManager
swift build    # SPM build (no Xcode installed, only CommandLineTools)
swift run      # launches menu bar app
```

No `xcodebuild` — system only has CommandLineTools. An `.xcodeproj` exists but is only useful if Xcode is installed later.

## Architecture

- **Entry point**: `main.swift` — creates `NSApplication`, sets `AppDelegate`, calls `app.run()`
- **AppDelegate**: owns `NSStatusItem` (menu bar icon), builds `NSMenu` dynamically, opens Preferences window via `NSHostingController`
- **TunnelManager** (`ObservableObject`): single source of truth — manages `Process` instances for `autossh`, polls port health every 15s, handles start/stop/CRUD
- **PersistenceManager**: JSON files in `~/Library/Application Support/SSHTunnelManager/`
- **PortChecker**: BSD socket TCP connect to `localhost:<port>` to verify tunnel health
- **Views**: SwiftUI `PreferencesWindow` (tabbed: Tunnels + Bastion), `TunnelListView`, `TunnelRowView`, `TunnelEditSheet`, `BastionConfigView`

## Key decisions

- `NSApp.setActivationPolicy(.accessory)` in `applicationDidFinishLaunching` — required for menu bar icon to appear when running as a bare binary (not a .app bundle)
- `main.swift` instead of `@main struct App` — the SwiftUI `App` with empty `Settings` scene didn't keep the run loop alive for a menu-bar-only app
- `LSUIElement=true` in Info.plist (for .xcodeproj builds) hides Dock icon
- No third-party dependencies — Foundation + AppKit + SwiftUI only
- autossh searched in `/opt/homebrew/bin`, `/usr/local/bin`, `/usr/bin`

## File layout

```
SSHTunnelManager/
├── Package.swift
├── SSHTunnelManager.xcodeproj/
└── SSHTunnelManager/
    ├── main.swift                     # NSApplication entry point
    ├── AppDelegate.swift              # Menu bar, status icon, Preferences window
    ├── Info.plist                      # LSUIElement (excluded from SPM build)
    ├── Models/
    │   ├── TunnelDefinition.swift     # Codable model + TunnelStatus enum
    │   └── BastionConfig.swift        # Codable bastion config
    ├── Managers/
    │   ├── TunnelManager.swift        # Process lifecycle, status polling, CRUD
    │   └── PersistenceManager.swift   # JSON read/write to App Support
    ├── Views/
    │   ├── PreferencesWindow.swift    # Tabbed prefs window
    │   ├── TunnelListView.swift       # Tunnel list + add/edit/delete sheets
    │   └── TunnelRowView.swift        # Single tunnel row component
    └── Utilities/
        └── PortChecker.swift          # TCP reachability check
```
