import Foundation
import Combine
import AppKit

final class TunnelManager: ObservableObject {
    @Published var tunnels: [TunnelDefinition] = []
    @Published var bastionConfig: BastionConfig = BastionConfig()
    @Published var statuses: [UUID: TunnelStatus] = [:]
    @Published var errorMessages: [UUID: String] = [:]
    @Published var autosshAvailable: Bool = true

    private var processes: [UUID: Process] = [:]
    private var processStartTimes: [UUID: Date] = [:]
    private var statusTimer: Timer?
    private let persistence = PersistenceManager.shared
    let logger = TunnelLogger()

    private static let autosshSearchPaths = [
        "/opt/homebrew/bin/autossh",
        "/usr/local/bin/autossh",
        "/usr/bin/autossh"
    ]

    init() {
        load()
        checkAutosshAvailability()
        startStatusPolling()
    }

    // MARK: - Persistence

    func load() {
        tunnels = persistence.loadTunnels().sorted { $0.sortOrder < $1.sortOrder }
        bastionConfig = persistence.loadBastionConfig()
        for tunnel in tunnels {
            if statuses[tunnel.id] == nil {
                statuses[tunnel.id] = .stopped
            }
        }
    }

    func save() {
        var indexed = tunnels
        for i in indexed.indices {
            indexed[i].sortOrder = i
        }
        tunnels = indexed
        persistence.saveTunnels(tunnels)
        persistence.saveBastionConfig(bastionConfig)
    }

    // MARK: - autossh Discovery

    private func findAutosshPath() -> String? {
        for path in Self.autosshSearchPaths {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    func checkAutosshAvailability() {
        autosshAvailable = findAutosshPath() != nil
    }

    // MARK: - Tunnel Lifecycle

    func startTunnel(_ tunnel: TunnelDefinition) {
        guard let autosshPath = findAutosshPath() else {
            statuses[tunnel.id] = .error
            errorMessages[tunnel.id] = "autossh not found. Install via: brew install autossh"
            return
        }

        guard bastionConfig.isConfigured else {
            statuses[tunnel.id] = .error
            errorMessages[tunnel.id] = "Bastion host not configured. Open Preferences to set it up."
            return
        }

        // Don't start if already running
        if let existing = processes[tunnel.id], existing.isRunning {
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: autosshPath)
        process.arguments = [
            "-M", "0",
            "-N",
            "-o", "ServerAliveInterval=30",
            "-o", "ServerAliveCountMax=3",
            "-o", "ExitOnForwardFailure=yes",
            "-o", "StrictHostKeyChecking=accept-new",
            // Bound the per-attempt TCP wait so a dead bastion can't tie up
            // the process for 75+ seconds per try.
            "-o", "ConnectTimeout=10",
            // Only one ssh-level connect attempt per autossh spawn; autossh
            // handles restarts with its own (gated) backoff.
            "-o", "ConnectionAttempts=1",
            "-L", "\(tunnel.localPort):\(tunnel.remoteHost):\(tunnel.remotePort)",
            "-p", "\(bastionConfig.bastionPort)",
            "\(bastionConfig.bastionUser)@\(bastionConfig.bastionHost)"
        ]
        var env = ProcessInfo.processInfo.environment
        env["AUTOSSH_POLL"] = "30"
        // ssh must stay up this long for autossh to reset the backoff; if ssh
        // keeps dying faster than this, autossh backs off exponentially.
        env["AUTOSSH_GATETIME"] = "30"
        // Hard cap on total restart attempts; prevents runaway retry storms
        // when the bastion is unreachable. Users restart the tunnel manually.
        env["AUTOSSH_MAXSTART"] = "5"
        // Ensure common paths are available for autossh/ssh
        let basePath = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        if let existing = env["PATH"], !existing.isEmpty {
            env["PATH"] = "\(basePath):\(existing)"
        } else {
            env["PATH"] = basePath
        }
        process.environment = env

        // Capture stderr into the tunnel log; stdout is discarded (autossh -N produces none).
        let stderrPipe = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderrPipe
        let tunnelIDForStderr = tunnel.id
        logger.attach(pipe: stderrPipe, tunnelID: tunnelIDForStderr) { [weak self] line in
            guard let self = self, Self.isInterestingErrorLine(line) else { return }
            self.errorMessages[tunnelIDForStderr] = Self.shortenErrorLine(line)
        }

        let tunnelID = tunnel.id
        process.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.processes.removeValue(forKey: tunnelID)
                self.processStartTimes.removeValue(forKey: tunnelID)
                let code = proc.terminationStatus
                if self.statuses[tunnelID] != .stopped {
                    if code != 0 {
                        self.statuses[tunnelID] = .error
                        let existing = self.errorMessages[tunnelID]
                        if existing == nil || existing?.isEmpty == true {
                            self.errorMessages[tunnelID] = "autossh exited with code \(code)"
                        }
                        self.logger.log(tunnelID, kind: .error, message: "autossh exited with code \(code)")
                    } else {
                        self.statuses[tunnelID] = .stopped
                        self.logger.log(tunnelID, kind: .event, message: "autossh exited cleanly")
                    }
                } else {
                    self.logger.log(tunnelID, kind: .event, message: "autossh terminated (code \(code))")
                }
            }
        }

        do {
            let commandLine = ([autosshPath] + (process.arguments ?? [])).joined(separator: " ")
            logger.log(tunnel.id, kind: .event, message: "Starting: \(commandLine)")
            try process.run()
            processes[tunnel.id] = process
            processStartTimes[tunnel.id] = Date()
            statuses[tunnel.id] = .connecting
            errorMessages.removeValue(forKey: tunnel.id)
            logger.log(tunnel.id, kind: .event, message: "Process launched (pid \(process.processIdentifier))")
            // Poll shortly after start to detect connection faster than the 15s interval
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                self?.pollStatuses()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8.0) { [weak self] in
                self?.pollStatuses()
            }
        } catch {
            statuses[tunnel.id] = .error
            errorMessages[tunnel.id] = "Failed to launch autossh: \(error.localizedDescription)"
            logger.log(tunnel.id, kind: .error, message: "Failed to launch autossh: \(error.localizedDescription)")
        }
    }

    func stopTunnel(_ tunnel: TunnelDefinition) {
        statuses[tunnel.id] = .stopped
        errorMessages.removeValue(forKey: tunnel.id)

        guard let process = processes[tunnel.id] else { return }

        if process.isRunning {
            logger.log(tunnel.id, kind: .event, message: "Stopping tunnel (pid \(process.processIdentifier))")
            process.terminate()
        }
        processes.removeValue(forKey: tunnel.id)
        processStartTimes.removeValue(forKey: tunnel.id)
    }

    func toggleTunnel(_ tunnel: TunnelDefinition) {
        if let process = processes[tunnel.id], process.isRunning {
            stopTunnel(tunnel)
        } else {
            startTunnel(tunnel)
        }
    }

    func startAll() {
        for tunnel in tunnels {
            startTunnel(tunnel)
        }
    }

    func stopAll() {
        for tunnel in tunnels {
            stopTunnel(tunnel)
        }
    }

    func startEnabledTunnels() {
        for tunnel in tunnels where tunnel.enabled {
            startTunnel(tunnel)
        }
    }

    func stopAllProcesses() {
        for (_, process) in processes {
            if process.isRunning {
                process.terminate()
            }
        }
        processes.removeAll()
        processStartTimes.removeAll()
    }

    // MARK: - Tunnel CRUD

    func addTunnel(_ tunnel: TunnelDefinition) {
        var t = tunnel
        t.sortOrder = tunnels.count
        tunnels.append(t)
        statuses[t.id] = .stopped
        save()
    }

    func updateTunnel(_ tunnel: TunnelDefinition) {
        if let idx = tunnels.firstIndex(where: { $0.id == tunnel.id }) {
            let wasRunning = processes[tunnel.id]?.isRunning ?? false
            if wasRunning {
                stopTunnel(tunnels[idx])
            }
            tunnels[idx] = tunnel
            save()
            if wasRunning {
                // Delay restart to allow the old process to release the port
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                    self?.startTunnel(tunnel)
                }
            }
        }
    }

    func deleteTunnel(_ tunnel: TunnelDefinition) {
        stopTunnel(tunnel)
        tunnels.removeAll { $0.id == tunnel.id }
        statuses.removeValue(forKey: tunnel.id)
        errorMessages.removeValue(forKey: tunnel.id)
        save()
    }

    func moveTunnels(from source: IndexSet, to destination: Int) {
        tunnels.move(fromOffsets: source, toOffset: destination)
        save()
    }

    // MARK: - Status Polling

    private func startStatusPolling() {
        statusTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.pollStatuses()
        }
    }

    private func pollStatuses() {
        // Snapshot mutable state on main thread before moving to background
        let currentTunnels = self.tunnels
        let processRunningMap = currentTunnels.reduce(into: [UUID: Bool]()) { dict, tunnel in
            dict[tunnel.id] = self.processes[tunnel.id]?.isRunning ?? false
        }
        let startTimes = self.processStartTimes
        let currentStatuses = self.statuses

        DispatchQueue.global(qos: .utility).async { [weak self] in
            var newStatuses: [UUID: TunnelStatus] = [:]

            for tunnel in currentTunnels {
                let processRunning = processRunningMap[tunnel.id] ?? false
                let portReachable = PortChecker.isPortReachable(tunnel.localPort)

                if portReachable {
                    newStatuses[tunnel.id] = .connected
                } else if processRunning {
                    // Grace period: 30 seconds after start
                    let startTime = startTimes[tunnel.id] ?? Date.distantPast
                    if Date().timeIntervalSince(startTime) < 30 {
                        newStatuses[tunnel.id] = .connecting
                    } else {
                        newStatuses[tunnel.id] = .error
                    }
                } else if currentStatuses[tunnel.id] == .error {
                    newStatuses[tunnel.id] = .error
                } else {
                    newStatuses[tunnel.id] = .stopped
                }
            }

            DispatchQueue.main.async {
                guard let self = self else { return }
                for (id, status) in newStatuses {
                    self.statuses[id] = status
                }
            }
        }
    }

    // MARK: - Aggregate Status

    var aggregateStatus: TunnelStatus {
        let activeStatuses = tunnels.compactMap { statuses[$0.id] }
        if activeStatuses.isEmpty { return .stopped }
        if activeStatuses.contains(.error) { return .error }
        if activeStatuses.contains(.connecting) { return .connecting }
        if activeStatuses.contains(.connected) { return .connected }
        return .stopped
    }

    func isRunning(_ tunnel: TunnelDefinition) -> Bool {
        processes[tunnel.id]?.isRunning ?? false
    }

    // MARK: - Stderr Parsing

    static let errorKeywords: [String] = [
        "permission denied", "connection refused", "connection timed out",
        "no route to host", "host key verification failed", "could not resolve",
        "operation timed out", "network is unreachable", "name or service not known",
        "remote port forwarding failed", "bind", "address already in use",
        "cannot fork", "fatal:", "error:", "open failed"
    ]

    static func isInterestingErrorLine(_ line: String) -> Bool {
        let lower = line.lowercased()
        return errorKeywords.contains(where: { lower.contains($0) })
    }

    static func shortenErrorLine(_ line: String) -> String {
        // Strip leading "ssh: " noise for tooltip display.
        var s = line
        if let range = s.range(of: "ssh: ") { s = String(s[range.upperBound...]) }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.count > 200 { s = String(s.prefix(200)) + "…" }
        return s
    }
}
