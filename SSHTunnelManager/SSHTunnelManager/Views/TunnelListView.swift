import SwiftUI

struct TunnelListView: View {
    @ObservedObject var tunnelManager: TunnelManager
    @State private var editingTunnel: TunnelDefinition?
    @State private var showingAddSheet = false
    @State private var tunnelToDelete: TunnelDefinition?
    @State private var showDeleteConfirm = false

    var body: some View {
        VStack(spacing: 0) {
            if tunnelManager.tunnels.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "network")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary)
                    Text("No Tunnels")
                        .font(.title2)
                        .foregroundColor(.secondary)
                    Text("Click + to add your first tunnel.")
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(tunnelManager.tunnels) { tunnel in
                        TunnelRowView(
                            tunnel: tunnel,
                            status: tunnelManager.statuses[tunnel.id] ?? .stopped,
                            errorMessage: tunnelManager.errorMessages[tunnel.id],
                            isRunning: tunnelManager.isRunning(tunnel),
                            onToggle: { tunnelManager.toggleTunnel(tunnel) },
                            onEdit: { editingTunnel = tunnel },
                            onDelete: {
                                tunnelToDelete = tunnel
                                showDeleteConfirm = true
                            }
                        )
                    }
                    .onMove { source, destination in
                        tunnelManager.moveTunnels(from: source, to: destination)
                    }
                }
            }

            // Bottom toolbar
            HStack {
                Button(action: { showingAddSheet = true }) {
                    Image(systemName: "plus")
                }

                Spacer()

                Button("Start All") { tunnelManager.startAll() }
                    .disabled(tunnelManager.tunnels.isEmpty)
                Button("Stop All") { tunnelManager.stopAll() }
                    .disabled(tunnelManager.tunnels.isEmpty)
            }
            .padding(12)
        }
        .sheet(isPresented: $showingAddSheet) {
            TunnelEditSheet(
                title: "Add Tunnel",
                tunnel: TunnelDefinition()
            ) { newTunnel in
                tunnelManager.addTunnel(newTunnel)
            }
        }
        .sheet(item: $editingTunnel) { tunnel in
            TunnelEditSheet(
                title: "Edit Tunnel",
                tunnel: tunnel
            ) { updated in
                tunnelManager.updateTunnel(updated)
            }
        }
        .alert("Delete Tunnel?", isPresented: $showDeleteConfirm) {
            Button("Delete", role: .destructive) {
                if let tunnel = tunnelToDelete {
                    tunnelManager.deleteTunnel(tunnel)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Are you sure you want to delete \"\(tunnelToDelete?.name ?? "")\"? Any active connection will be stopped.")
        }
    }
}

// MARK: - Add/Edit Sheet

struct TunnelEditSheet: View {
    let title: String
    @State var tunnel: TunnelDefinition
    let onSave: (TunnelDefinition) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var localPortString: String = ""
    @State private var remotePortString: String = ""

    var body: some View {
        VStack(spacing: 16) {
            Text(title)
                .font(.headline)

            Form {
                TextField("Name", text: $tunnel.name)
                TextField("Local Port", text: $localPortString)
                TextField("Remote Host", text: $tunnel.remoteHost)
                TextField("Remote Port", text: $remotePortString)
                Toggle("Autostart", isOn: $tunnel.enabled)
            }

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("Save") {
                    tunnel.localPort = Int(localPortString) ?? 0
                    tunnel.remotePort = Int(remotePortString) ?? 0
                    onSave(tunnel)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(tunnel.name.isEmpty || localPortString.isEmpty || tunnel.remoteHost.isEmpty || remotePortString.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 400)
        .onAppear {
            localPortString = tunnel.localPort > 0 ? "\(tunnel.localPort)" : ""
            remotePortString = tunnel.remotePort > 0 ? "\(tunnel.remotePort)" : ""
        }
    }
}
