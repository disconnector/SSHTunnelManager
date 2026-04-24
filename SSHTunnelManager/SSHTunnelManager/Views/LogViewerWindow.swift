import SwiftUI
import AppKit

struct LogViewerWindow: View {
    @ObservedObject var tunnelManager: TunnelManager
    @ObservedObject var logger: TunnelLogger

    @State private var selectedTunnelID: UUID?
    @State private var autoScroll: Bool = true

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        VStack(spacing: 0) {
            // Top bar: tunnel picker + actions
            HStack {
                Picker("Tunnel", selection: $selectedTunnelID) {
                    ForEach(tunnelManager.tunnels) { tunnel in
                        Text(tunnel.name).tag(Optional(tunnel.id))
                    }
                    if tunnelManager.tunnels.isEmpty {
                        Text("No tunnels").tag(UUID?.none)
                    }
                }
                .pickerStyle(.menu)
                .frame(maxWidth: 260)

                Spacer()

                Toggle("Auto-scroll", isOn: $autoScroll)
                    .toggleStyle(.checkbox)

                Button {
                    copyLogToPasteboard()
                } label: {
                    Label("Copy", systemImage: "doc.on.doc")
                }
                .disabled(currentEntries.isEmpty)

                Button {
                    revealInFinder()
                } label: {
                    Label("Reveal", systemImage: "folder")
                }
                .disabled(selectedTunnelID == nil)

                Button(role: .destructive) {
                    if let id = selectedTunnelID { logger.clear(id) }
                } label: {
                    Label("Clear", systemImage: "trash")
                }
                .disabled(selectedTunnelID == nil)
            }
            .padding(10)

            Divider()

            // Log content
            if currentEntries.isEmpty {
                VStack {
                    Spacer()
                    Text(selectedTunnelID == nil ? "Select a tunnel." : "No log output yet.")
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(currentEntries) { entry in
                                logLine(entry)
                                    .id(entry.id)
                            }
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onChange(of: currentEntries.last?.id) { _ in
                        if autoScroll, let last = currentEntries.last?.id {
                            withAnimation(.linear(duration: 0.1)) {
                                proxy.scrollTo(last, anchor: .bottom)
                            }
                        }
                    }
                    .onAppear {
                        if let last = currentEntries.last?.id {
                            proxy.scrollTo(last, anchor: .bottom)
                        }
                    }
                }
            }
        }
        .frame(minWidth: 600, minHeight: 400)
        .onAppear {
            if selectedTunnelID == nil {
                selectedTunnelID = tunnelManager.tunnels.first?.id
            }
        }
    }

    // MARK: - Subviews

    @ViewBuilder
    private func logLine(_ entry: TunnelLogEntry) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(Self.timeFormatter.string(from: entry.timestamp))
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
            Text(entry.kind.rawValue.uppercased())
                .font(.system(.caption2, design: .monospaced))
                .foregroundColor(color(for: entry.kind))
                .frame(width: 54, alignment: .leading)
            Text(entry.message)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .foregroundColor(entry.kind == .error ? .red : .primary)
        }
    }

    private func color(for kind: TunnelLogEntry.Kind) -> Color {
        switch kind {
        case .info: return .secondary
        case .stderr: return .orange
        case .event: return .blue
        case .error: return .red
        }
    }

    // MARK: - Helpers

    private var currentEntries: [TunnelLogEntry] {
        guard let id = selectedTunnelID else { return [] }
        return logger.entries[id] ?? []
    }

    private func copyLogToPasteboard() {
        let text = currentEntries.map {
            "[\(Self.timeFormatter.string(from: $0.timestamp))] [\($0.kind.rawValue)] \($0.message)"
        }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func revealInFinder() {
        guard let id = selectedTunnelID else { return }
        let url = logger.logFileURL(for: id)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }
}
