import Foundation

enum TunnelStatus: String, Codable {
    case stopped
    case connecting
    case connected
    case error
}

struct TunnelDefinition: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var localPort: Int
    var remoteHost: String
    var remotePort: Int
    var enabled: Bool
    var sortOrder: Int

    init(
        id: UUID = UUID(),
        name: String = "",
        localPort: Int = 0,
        remoteHost: String = "",
        remotePort: Int = 0,
        enabled: Bool = false,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.localPort = localPort
        self.remoteHost = remoteHost
        self.remotePort = remotePort
        self.enabled = enabled
        self.sortOrder = sortOrder
    }
}
