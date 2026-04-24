import AppKit
import SwiftUI
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var tunnelManager: TunnelManager!
    private let loginItemManager = LoginItemManager()
    private var preferencesWindow: NSWindow?
    private var logViewerWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Required for menu bar apps built outside a .app bundle (e.g. swift run)
        NSApp.setActivationPolicy(.accessory)

        tunnelManager = TunnelManager()

        // Create the status item
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusIcon()

        // Build the menu
        rebuildMenu()

        // Observe changes to rebuild menu and update icon
        tunnelManager.$statuses
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusIcon()
                self?.rebuildMenu()
            }
            .store(in: &cancellables)

        tunnelManager.$tunnels
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.rebuildMenu()
            }
            .store(in: &cancellables)

        // Autostart enabled tunnels
        if tunnelManager.autosshAvailable && tunnelManager.bastionConfig.isConfigured {
            tunnelManager.startEnabledTunnels()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        tunnelManager.stopAllProcesses()
    }

    // MARK: - Status Icon

    private func updateStatusIcon() {
        guard let button = statusItem.button else { return }

        let symbolName = "shield.checkered"
        let color: NSColor
        switch tunnelManager.aggregateStatus {
        case .connected:  color = .systemGreen
        case .error:      color = .systemRed
        case .connecting: color = .systemYellow
        case .stopped:    color = .secondaryLabelColor
        }

        if let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: "SSH Tunnels") {
            // Palette config both sizes the glyph and applies a color;
            // must NOT be a template image, otherwise the system overrides the color.
            let size = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            let palette = NSImage.SymbolConfiguration(paletteColors: [color])
            let configured = base
                .withSymbolConfiguration(size)?
                .withSymbolConfiguration(palette)
                ?? base
            configured.isTemplate = false
            button.image = configured
            button.contentTintColor = nil
            button.title = ""
        } else {
            button.image = nil
            button.title = "SSH"
        }
    }

    // MARK: - Menu Construction

    private func rebuildMenu() {
        let menu = NSMenu()

        if !tunnelManager.autosshAvailable {
            let warning = NSMenuItem(title: "⚠ autossh not found", action: nil, keyEquivalent: "")
            warning.isEnabled = false
            menu.addItem(warning)

            let install = NSMenuItem(title: "Install: brew install autossh", action: nil, keyEquivalent: "")
            install.isEnabled = false
            menu.addItem(install)
            menu.addItem(.separator())
        }

        if !tunnelManager.bastionConfig.isConfigured {
            let warning = NSMenuItem(title: "⚠ Bastion not configured", action: nil, keyEquivalent: "")
            warning.isEnabled = false
            menu.addItem(warning)
            menu.addItem(.separator())
        }

        if tunnelManager.tunnels.isEmpty {
            let empty = NSMenuItem(title: "No tunnels defined", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for tunnel in tunnelManager.tunnels {
                let status = tunnelManager.statuses[tunnel.id] ?? .stopped
                let dot = statusDot(for: status)
                let title = "\(dot) \(tunnel.name) (:\(tunnel.localPort))"
                let item = NSMenuItem(title: title, action: #selector(toggleTunnel(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = tunnel.id
                if let error = tunnelManager.errorMessages[tunnel.id] {
                    item.toolTip = error
                }
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())

        if !tunnelManager.tunnels.isEmpty {
            let startAll = NSMenuItem(title: "Start All", action: #selector(startAllTunnels), keyEquivalent: "")
            startAll.target = self
            menu.addItem(startAll)

            let stopAll = NSMenuItem(title: "Stop All", action: #selector(stopAllTunnels), keyEquivalent: "")
            stopAll.target = self
            menu.addItem(stopAll)

            menu.addItem(.separator())
        }

        let logs = NSMenuItem(title: "View Logs...", action: #selector(openLogViewer), keyEquivalent: "l")
        logs.target = self
        menu.addItem(logs)

        let prefs = NSMenuItem(title: "Preferences...", action: #selector(openPreferences), keyEquivalent: ",")
        prefs.target = self
        menu.addItem(prefs)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit SSH Tunnel Manager", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
    }

    private func statusDot(for status: TunnelStatus) -> String {
        switch status {
        case .connected: return "🟢"
        case .connecting: return "🟡"
        case .error: return "🔴"
        case .stopped: return "⚪"
        }
    }

    // MARK: - Actions

    @objc private func toggleTunnel(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID,
              let tunnel = tunnelManager.tunnels.first(where: { $0.id == id }) else { return }
        tunnelManager.toggleTunnel(tunnel)
    }

    @objc private func startAllTunnels() {
        tunnelManager.startAll()
    }

    @objc private func stopAllTunnels() {
        tunnelManager.stopAll()
    }

    @objc private func openPreferences() {
        if let window = preferencesWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let prefsView = PreferencesWindow(tunnelManager: tunnelManager, loginItemManager: loginItemManager)
        let hostingController = NSHostingController(rootView: prefsView)

        let window = NSWindow(contentViewController: hostingController)
        window.title = "SSH Tunnel Manager — Preferences"
        window.setContentSize(NSSize(width: 600, height: 500))
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.minSize = NSSize(width: 500, height: 400)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        preferencesWindow = window
    }

    @objc private func openLogViewer() {
        if let window = logViewerWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let view = LogViewerWindow(tunnelManager: tunnelManager, logger: tunnelManager.logger)
        let hostingController = NSHostingController(rootView: view)

        let window = NSWindow(contentViewController: hostingController)
        window.title = "SSH Tunnel Manager — Logs"
        window.setContentSize(NSSize(width: 720, height: 500))
        window.styleMask = [.titled, .closable, .resizable, .miniaturizable]
        window.minSize = NSSize(width: 600, height: 400)
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        logViewerWindow = window
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
