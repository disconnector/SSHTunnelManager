import Foundation
import Network

final class PortChecker {
    /// Checks if a TCP connection can be established to localhost on the given port.
    static func isPortReachable(_ port: Int, timeout: TimeInterval = 2.0) -> Bool {
        let semaphore = DispatchSemaphore(value: 0)
        var reachable = false

        let connection = NWConnection(
            host: "127.0.0.1",
            port: NWEndpoint.Port(integerLiteral: UInt16(port)),
            using: .tcp
        )

        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                reachable = true
                semaphore.signal()
            case .failed, .cancelled:
                semaphore.signal()
            case .waiting:
                // Connection can't proceed (e.g. no route) — treat as unreachable
                connection.cancel()
            default:
                break
            }
        }

        connection.start(queue: DispatchQueue.global(qos: .utility))
        _ = semaphore.wait(timeout: .now() + timeout)
        connection.cancel()

        return reachable
    }
}
