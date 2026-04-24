# SSH Tunnel Manager

A native macOS menu bar application that manages SSH local port-forwarding tunnels through a bastion host using `autossh`.

## Prerequisites

- macOS Ventura 13.0 or later
- [Homebrew](https://brew.sh)
- `autossh` and `gh` (GitHub CLI):
  ```bash
  brew install autossh gh
  ```
- SSH key-based authentication configured for your bastion host (no password prompts)

## SSH Key Setup

1. Generate a key pair if you don't have one:
   ```bash
   ssh-keygen -t ed25519
   ```
2. Copy your public key to the bastion host:
   ```bash
   ssh-copy-id -p 2222 user@bastion-host
   ```
3. Verify passwordless login works:
   ```bash
   ssh -p 2222 user@bastion-host echo ok
   ```

## Installing

The quickest way to install as a real macOS app (so you can enable Launch at Login) is:

```bash
cd SSHTunnelManager
./scripts/install.sh
```

This builds a Release binary with Swift Package Manager, assembles a proper
`SSHTunnelManager.app` bundle, ad-hoc signs it, and installs it to
`~/Applications/SSHTunnelManager.app`. Only the Xcode Command Line Tools are
required — full Xcode is not. Launch it from Spotlight or:

```bash
open ~/Applications/SSHTunnelManager.app
```

## Building manually

### With Xcode

Open `SSHTunnelManager.xcodeproj` in Xcode and build (Cmd+B).

### With Swift Package Manager (dev / quick run)

```bash
cd SSHTunnelManager
swift build
swift run
```

Note: the SwiftPM build produces a bare executable, not a `.app` bundle, so
Launch at Login is not available from an SPM build — use `scripts/install.sh`
for that.

## Usage

1. **Configure the bastion host**: Click the menu bar icon → Preferences → Bastion tab. Enter your bastion host, port (default 2222), and username.

2. **Add tunnels**: In Preferences → Tunnels tab, click **+** to add a tunnel. Provide:
   - A friendly name (e.g., "Proxmox UI")
   - Local port (the port on your Mac)
   - Remote host (internal hostname/IP reachable from the bastion)
   - Remote port
   - Whether to autostart on app launch

3. **Start/stop tunnels**: Click a tunnel in the menu bar dropdown to toggle it, or use Start All / Stop All.

4. **Launch at Login**: Preferences → General → enable "Launch at Login". Requires the app to be installed under `/Applications` or `~/Applications` (use `scripts/install.sh`).

5. **Status indicators**:
   - Green: connected (port is reachable)
   - Yellow: connecting (within 30s grace period)
   - Red: error
   - Gray: stopped

## Logs

Every tunnel's `autossh`/`ssh` stderr output and lifecycle events are captured.

- **In-app viewer**: menu bar → **View Logs...** (⌘L). Pick a tunnel from the dropdown; entries are live-streamed and can be copied or cleared.
- **On-disk logs**: `~/Library/Logs/SSHTunnelManager/<tunnel-id>.log`, rotated at ~1 MB (one `.1` backup kept). Click **Reveal** in the log viewer to open the file in Finder.
- **Row tooltips**: a detected error line (e.g. `Permission denied`, `Connection refused`, `Host key verification failed`) is shown when you hover a tunnel in the menu bar.

## How It Works

Each tunnel spawns an `autossh` process with:
```
AUTOSSH_POLL=30 AUTOSSH_GATETIME=30 AUTOSSH_MAXSTART=5 \
autossh -M 0 -N \
  -o ServerAliveInterval=30 -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -o StrictHostKeyChecking=accept-new \
  -o ConnectTimeout=10 -o ConnectionAttempts=1 \
  -L localPort:remoteHost:remotePort \
  -p bastionPort user@bastionHost
```

`ConnectTimeout=10` / `ConnectionAttempts=1` bound each connect attempt, and
`AUTOSSH_GATETIME=30` / `AUTOSSH_MAXSTART=5` cap the retry loop so an
unreachable bastion can't produce a restart storm.

The app polls every 5 seconds by attempting TCP connections to `localhost:<localPort>` to verify tunnel health.

All `autossh` processes are terminated when the app quits.

## Data Storage

Configuration is stored as JSON in `~/Library/Application Support/SSHTunnelManager/`:
- `tunnels.json` — tunnel definitions
- `bastion.json` — bastion host configuration

## Development

### Running the tests

The test target uses `XCTest`, which ships with full Xcode but **not** with the
bare Command Line Tools. If `xcode-select -p` points at `CommandLineTools`,
set `DEVELOPER_DIR` for the test run:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

To make that permanent, either export `DEVELOPER_DIR` in your shell profile or
run `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`.
