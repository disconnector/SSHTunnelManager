import SwiftUI

struct PreferencesWindow: View {
    @ObservedObject var tunnelManager: TunnelManager

    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            TunnelListView(tunnelManager: tunnelManager)
                .tabItem {
                    Label("Tunnels", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .tag(0)

            BastionConfigView(tunnelManager: tunnelManager)
                .tabItem {
                    Label("Bastion", systemImage: "server.rack")
                }
                .tag(1)
        }
        .frame(minWidth: 500, minHeight: 400)
    }
}

// MARK: - Bastion Configuration View

struct BastionConfigView: View {
    @ObservedObject var tunnelManager: TunnelManager

    @State private var host: String = ""
    @State private var portString: String = ""
    @State private var user: String = ""
    @State private var saved = false

    var body: some View {
        Form {
            Section {
                TextField("Bastion Host", text: $host)
                    .textFieldStyle(.roundedBorder)
                TextField("Port", text: $portString)
                    .textFieldStyle(.roundedBorder)
                TextField("User", text: $user)
                    .textFieldStyle(.roundedBorder)
            } header: {
                Text("Bastion Host Configuration")
                    .font(.headline)
            }

            Section {
                HStack {
                    Spacer()
                    if saved {
                        Text("Saved!")
                            .foregroundColor(.green)
                            .transition(.opacity)
                    }
                    Button("Save") {
                        tunnelManager.bastionConfig = BastionConfig(
                            bastionHost: host,
                            bastionPort: Int(portString) ?? 2222,
                            bastionUser: user
                        )
                        tunnelManager.save()
                        saved = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                            saved = false
                        }
                    }
                    .disabled(host.isEmpty || user.isEmpty)
                }
            }

            if !tunnelManager.autosshAvailable {
                Section {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(.yellow)
                        VStack(alignment: .leading) {
                            Text("autossh not found")
                                .font(.headline)
                            Text("Install it with: brew install autossh")
                                .font(.caption)
                                .foregroundColor(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                } header: {
                    Text("Warning")
                }
            }
        }
        .padding()
        .onAppear {
            host = tunnelManager.bastionConfig.bastionHost
            portString = "\(tunnelManager.bastionConfig.bastionPort)"
            user = tunnelManager.bastionConfig.bastionUser
        }
    }
}
