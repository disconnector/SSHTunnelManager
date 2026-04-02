import SwiftUI

struct TunnelRowView: View {
    let tunnel: TunnelDefinition
    let status: TunnelStatus
    let errorMessage: String?
    let isRunning: Bool
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            // Status indicator
            Circle()
                .fill(statusColor)
                .frame(width: 10, height: 10)

            // Tunnel info
            VStack(alignment: .leading, spacing: 2) {
                Text(tunnel.name)
                    .font(.headline)
                HStack(spacing: 4) {
                    Text("localhost:\(tunnel.localPort)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("→")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text("\(tunnel.remoteHost):\(tunnel.remotePort)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                if let error = errorMessage {
                    Text(error)
                        .font(.caption2)
                        .foregroundColor(.red)
                        .lineLimit(1)
                }
            }

            Spacer()

            // Autostart badge
            if tunnel.enabled {
                Text("AUTO")
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.blue.opacity(0.2))
                    .cornerRadius(4)
            }

            // Toggle button
            Button(action: onToggle) {
                Image(systemName: isRunning ? "stop.circle.fill" : "play.circle.fill")
                    .font(.title2)
                    .foregroundColor(isRunning ? .red : .green)
            }
            .buttonStyle(.borderless)

            // Edit button
            Button(action: onEdit) {
                Image(systemName: "pencil.circle")
                    .font(.title2)
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.borderless)

            // Delete button
            Button(action: onDelete) {
                Image(systemName: "trash.circle")
                    .font(.title2)
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
    }

    private var statusColor: Color {
        switch status {
        case .connected: return .green
        case .connecting: return .yellow
        case .error: return .red
        case .stopped: return .gray
        }
    }
}
