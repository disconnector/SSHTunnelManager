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

## Building

### With Xcode

Open `SSHTunnelManager.xcodeproj` in Xcode and build (Cmd+B).

### With Swift Package Manager

```bash
cd SSHTunnelManager
swift build
```

The built binary will be at `.build/debug/SSHTunnelManager`.

### Running

```bash
swift run
# or
.build/debug/SSHTunnelManager
```

## Usage

1. **Configure the bastion host**: Click the menu bar icon → Preferences → Bastion tab. Enter your bastion host, port (default 2222), and username.

2. **Add tunnels**: In Preferences → Tunnels tab, click **+** to add a tunnel. Provide:
   - A friendly name (e.g., "Proxmox UI")
   - Local port (the port on your Mac)
   - Remote host (internal hostname/IP reachable from the bastion)
   - Remote port
   - Whether to autostart on app launch

3. **Start/stop tunnels**: Click a tunnel in the menu bar dropdown to toggle it, or use Start All / Stop All.

4. **Status indicators**:
   - Green: connected (port is reachable)
   - Yellow: connecting (within 30s grace period)
   - Red: error
   - Gray: stopped

## How It Works

Each tunnel spawns an `autossh` process with:
```
AUTOSSH_POLL=30 autossh -M 0 -N \
  -o ServerAliveInterval=30 -o ServerAliveCountMax=3 \
  -o ExitOnForwardFailure=yes \
  -L localPort:remoteHost:remotePort \
  -p bastionPort user@bastionHost
```

The app polls every 5 seconds by attempting TCP connections to `localhost:<localPort>` to verify tunnel health.

All `autossh` processes are terminated when the app quits.

## Data Storage

Configuration is stored as JSON in `~/Library/Application Support/SSHTunnelManager/`:
- `tunnels.json` — tunnel definitions
- `bastion.json` — bastion host configuration
