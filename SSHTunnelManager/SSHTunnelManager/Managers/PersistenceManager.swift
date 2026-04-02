import Foundation

final class PersistenceManager {
    static let shared = PersistenceManager()

    private let fileManager = FileManager.default

    private var appSupportDir: URL {
        let url = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("SSHTunnelManager", isDirectory: true)
        if !fileManager.fileExists(atPath: url.path) {
            try? fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    private var tunnelsFileURL: URL {
        appSupportDir.appendingPathComponent("tunnels.json")
    }

    private var bastionFileURL: URL {
        appSupportDir.appendingPathComponent("bastion.json")
    }

    // MARK: - Tunnels

    func loadTunnels() -> [TunnelDefinition] {
        guard let data = try? Data(contentsOf: tunnelsFileURL) else { return [] }
        return (try? JSONDecoder().decode([TunnelDefinition].self, from: data)) ?? []
    }

    func saveTunnels(_ tunnels: [TunnelDefinition]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        guard let data = try? encoder.encode(tunnels) else { return }
        try? data.write(to: tunnelsFileURL, options: .atomic)
    }

    // MARK: - Bastion Config

    func loadBastionConfig() -> BastionConfig {
        guard let data = try? Data(contentsOf: bastionFileURL) else { return BastionConfig() }
        return (try? JSONDecoder().decode(BastionConfig.self, from: data)) ?? BastionConfig()
    }

    func saveBastionConfig(_ config: BastionConfig) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        guard let data = try? encoder.encode(config) else { return }
        try? data.write(to: bastionFileURL, options: .atomic)
    }
}
