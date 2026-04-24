import Foundation
import Combine

struct TunnelLogEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: Date
    let kind: Kind
    let message: String

    enum Kind: String {
        case info
        case stderr
        case event
        case error
    }
}

/// Per-tunnel log store: in-memory ring buffer + on-disk tee with simple rotation.
final class TunnelLogger: ObservableObject {
    /// Published map of tunnel id → recent log entries (capped).
    @Published private(set) var entries: [UUID: [TunnelLogEntry]] = [:]

    let maxEntriesPerTunnel: Int
    let maxFileSize: UInt64 // bytes before rotation
    private let customDirectory: URL?
    private let queue = DispatchQueue(label: "com.sshbot.SSHTunnelManager.logger", qos: .utility)
    private let fileManager = FileManager.default

    private let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    init(maxEntriesPerTunnel: Int = 500,
         maxFileSize: UInt64 = 1_000_000,
         directory: URL? = nil) {
        self.maxEntriesPerTunnel = maxEntriesPerTunnel
        self.maxFileSize = maxFileSize
        self.customDirectory = directory
    }

    // MARK: - Directory

    var logsDirectory: URL {
        let base = customDirectory ?? fileManager.urls(for: .libraryDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Logs", isDirectory: true)
            .appendingPathComponent("SSHTunnelManager", isDirectory: true)
        if !fileManager.fileExists(atPath: base.path) {
            try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
        }
        return base
    }

    /// Blocks the calling thread until all pending file I/O is complete.
    /// Exposed for tests.
    func _flushForTesting() {
        queue.sync {}
    }

    func logFileURL(for tunnelID: UUID) -> URL {
        logsDirectory.appendingPathComponent("\(tunnelID.uuidString).log")
    }

    // MARK: - Public API

    func log(_ tunnelID: UUID, kind: TunnelLogEntry.Kind, message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let entry = TunnelLogEntry(timestamp: Date(), kind: kind, message: trimmed)

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            var list = self.entries[tunnelID] ?? []
            list.append(entry)
            if list.count > self.maxEntriesPerTunnel {
                list.removeFirst(list.count - self.maxEntriesPerTunnel)
            }
            self.entries[tunnelID] = list
        }

        queue.async { [weak self] in
            self?.appendToFile(tunnelID: tunnelID, entry: entry)
        }
    }

    func clear(_ tunnelID: UUID) {
        DispatchQueue.main.async { [weak self] in
            self?.entries[tunnelID] = []
        }
        queue.async { [weak self] in
            guard let self = self else { return }
            let url = self.logFileURL(for: tunnelID)
            try? self.fileManager.removeItem(at: url)
            let rotated = url.appendingPathExtension("1")
            try? self.fileManager.removeItem(at: rotated)
        }
    }

    func purge(_ tunnelID: UUID) {
        clear(tunnelID)
    }

    // MARK: - Stderr streaming

    /// Attach a readability handler to a Pipe that logs every line as .stderr.
    /// `onLine` is invoked on the main queue for each received line.
    func attach(pipe: Pipe, tunnelID: UUID, onLine: ((String) -> Void)? = nil) {
        var buffer = Data()
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                if !buffer.isEmpty, let line = String(data: buffer, encoding: .utf8) {
                    self?.log(tunnelID, kind: .stderr, message: line)
                    if let onLine = onLine {
                        DispatchQueue.main.async { onLine(line) }
                    }
                }
                buffer.removeAll()
                handle.readabilityHandler = nil
                return
            }
            buffer.append(data)
            while let newlineRange = buffer.range(of: Data([0x0A])) {
                let lineData = buffer.subdata(in: 0..<newlineRange.lowerBound)
                buffer.removeSubrange(0..<newlineRange.upperBound)
                if let line = String(data: lineData, encoding: .utf8) {
                    self?.log(tunnelID, kind: .stderr, message: line)
                    if let onLine = onLine {
                        DispatchQueue.main.async { onLine(line) }
                    }
                }
            }
        }
    }

    // MARK: - File I/O

    private func appendToFile(tunnelID: UUID, entry: TunnelLogEntry) {
        let url = logFileURL(for: tunnelID)
        let line = "[\(dateFormatter.string(from: entry.timestamp))] [\(entry.kind.rawValue)] \(entry.message)\n"
        guard let data = line.data(using: .utf8) else { return }

        rotateIfNeeded(url: url)

        if !fileManager.fileExists(atPath: url.path) {
            fileManager.createFile(atPath: url.path, contents: data)
            return
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        }
    }

    private func rotateIfNeeded(url: URL) {
        guard let attrs = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? UInt64,
              size >= maxFileSize else { return }
        let rotated = url.appendingPathExtension("1")
        try? fileManager.removeItem(at: rotated)
        try? fileManager.moveItem(at: url, to: rotated)
    }
}
