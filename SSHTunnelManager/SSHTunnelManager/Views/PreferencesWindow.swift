import SwiftUI

struct PreferencesWindow: View {
    @ObservedObject var tunnelManager: TunnelManager
    @ObservedObject var loginItemManager: LoginItemManager

    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            GeneralSettingsView(loginItemManager: loginItemManager)
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }
                .tag(0)

            TunnelListView(tunnelManager: tunnelManager)
                .tabItem {
                    Label("Tunnels", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .tag(1)

            BastionConfigView(tunnelManager: tunnelManager)
                .tabItem {
                    Label("Bastion", systemImage: "server.rack")
                }
                .tag(2)
        }
        .frame(minWidth: 500, minHeight: 400)
    }
}

// MARK: - General Settings View

struct GeneralSettingsView: View {
    @ObservedObject var loginItemManager: LoginItemManager

    var body: some View {
        Form {
            Section {
                Toggle("Launch at Login", isOn: Binding(
                    get: { loginItemManager.isEnabled },
                    set: { loginItemManager.setEnabled($0) }
                ))
                Text(loginItemManager.statusDescription)
                    .font(.caption)
                    .foregroundColor(.secondary)
                if let error = loginItemManager.lastError {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            } header: {
                Text("Startup")
                    .font(.headline)
            } footer: {
                Text("The app must be installed to /Applications or ~/Applications for Launch at Login to work.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
        .onAppear { loginItemManager.refresh() }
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
