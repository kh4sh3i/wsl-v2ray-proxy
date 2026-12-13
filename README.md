# 🚀 WSL V2Ray Proxy

### Automatic SOCKS5 Proxy Management for WSL2

<p align="center">
  <img src="https://img.shields.io/badge/Platform-WSL2-blue?style=for-the-badge&logo=linux" alt="WSL2"/>
  <img src="https://img.shields.io/badge/Proxy-V2Ray-brightgreen?style=for-the-badge" alt="V2Ray"/>
  <img src="https://img.shields.io/badge/Language-Bash-4EAA25?style=for-the-badge&logo=gnubash&logoColor=white" alt="Bash"/>
  <img src="https://img.shields.io/badge/License-MIT-yellow?style=for-the-badge" alt="MIT License"/>
</p>

**Stop managing your WSL proxy manually!**

WSL V2Ray Proxy is a lightweight Bash-based utility that automatically detects your Windows host gateway, monitors your V2Ray SOCKS5 service, and manages proxy environment variables inside WSL.

No more hardcoded IP addresses. No more manually switching proxy settings. Just start V2Ray on Windows and let WSL handle the rest. ✨

---

## ✨ Features

| Feature | Description |
|---|---|
| 🔍 Dynamic Gateway Detection | Automatically detects the Windows host IP from the WSL default route. |
| 🔄 Background Monitoring | Checks V2Ray availability every 3 seconds. |
| 🟢 Automatic Proxy Activation | Enables SOCKS5 proxy settings when V2Ray becomes available. |
| 🔴 Automatic Proxy Deactivation | Removes proxy variables when V2Ray becomes unavailable. |
| 🌐 Dynamic IP Updates | Automatically updates the proxy endpoint when the Windows gateway changes. |
| 🖥️ Shell Integration | Loads proxy configuration automatically in new interactive Bash sessions. |
| ⚡ Manual Controls | Provides simple commands to manage proxy behavior. |
| 📦 Lightweight | No Python, external libraries, or additional packages required beyond standard system utilities. |

## 🛠️ Requirements

Before installation, make sure you have:

- Windows 10 or Windows 11
- WSL2
- Ubuntu or another Bash-based Linux distribution
- V2Ray client running on Windows
- SOCKS5 listener accessible from WSL (default port: `10808`)

> [!IMPORTANT]
> Your V2Ray SOCKS5 listener must accept connections from the WSL virtual network. A listener bound exclusively to `127.0.0.1` on Windows may not be accessible from WSL.

## 📥 Installation

### 1. Clone the repository

```bash
git clone https://github.com/YOUR_USERNAME/wsl-v2ray-proxy.git
cd wsl-v2ray-proxy
```

### 2. Make the installer executable

```bash
chmod +x install.sh
```

### 3. Run the installer

```bash
./install.sh
```

🎉 That's it!

The installer automatically:

- 📁 Creates the configuration directories.
- ⚙️ Installs the proxy management scripts.
- 💾 Backs up your existing `.bashrc`.
- 🔧 Adds the shell integration block.
- 🚀 Starts the background monitor.
- 🔄 Loads the configuration into the current terminal.

**No manual `source ~/.bashrc` required!**

## ⚙️ How It Works

The background monitor checks the Windows SOCKS5 endpoint every 3 seconds.

```text
        ┌──────────────────────────┐
        │      Windows Host        │
        │                          │
        │       V2Ray Client       │
        │       SOCKS5 :10808      │
        └────────────┬─────────────┘
                     │
                     │ WSL Virtual Network
                     │
        ┌────────────▼─────────────┐
        │          WSL2            │
        │                          │
        │    Gateway Detection     │
        │            │             │
        │    Background Monitor   │
        │       Every 3 sec       │
        │            │             │
        │    ┌───────▼───────┐     │
        │    │ V2Ray Status  │     │
        │    └───────┬───────┘     │
        │            │             │
        │     ┌──────┴──────┐      │
        │     ▼             ▼      │
        │   V2Ray ON     V2Ray OFF │
        │     │             │      │
        │  Enable Proxy  Clear Proxy│
        └──────────────────────────┘
```

### 🔄 Automatic Behavior

| Windows V2Ray Status | WSL Behavior |
|---|---|
| 🟢 Running | Proxy automatically enabled |
| 🔴 Stopped | Proxy variables removed |
| 🔄 Gateway changed | Proxy endpoint updated |
| 🆕 New terminal opened | Configuration loaded automatically |

## ⌨️ Available Commands

| Command | Description |
|---|---|
| `proxy-status` | 📊 Display current proxy and monitor status |
| `proxy-on` | 🟢 Enable automatic proxy mode |
| `proxy-off` | 🔴 Disable proxy in the current shell |
| `proxy-auto` | 🔄 Return to automatic mode |
| `proxy-monitor-stop` | ⏹️ Stop the background monitor |

### 💡 Usage Examples

**Check current status:**

```bash
proxy-status
```

**Enable automatic mode:**

```bash
proxy-on
```

**Disable proxy in the current shell:**

```bash
proxy-off
```

**Return to automatic mode:**

```bash
proxy-auto
```

## 🔧 Configuration

The default SOCKS5 port is:

```bash
10808
```

To use a different port, set the environment variable before loading the configuration:

```bash
export WSL_V2RAY_PORT=10809
```

The proxy uses the `socks5h` scheme, allowing DNS resolution to take place through the SOCKS5 proxy.

## ⚠️ Important Notes

- The monitor checks TCP port availability, not the actual health of the V2Ray tunnel.
- Environment variable changes affect the current shell and processes launched from it. Already-running applications do not automatically inherit updated settings.
- `proxy-off` disables proxy settings only in the current shell.
- The monitor runs in the background and starts automatically when a new interactive shell is opened.
- The default implementation is designed for WSL2 using a default gateway route.
- Automatic detection is based on SOCKS5 port availability.

## 🗑️ Uninstallation

To remove WSL V2Ray Proxy:

**1. Remove the integration block from `.bashrc`:**

```bash
sed -i '/^# >>> WSL V2Ray Proxy >>>$/,/^# <<< WSL V2Ray Proxy <<</d' ~/.bashrc
```

**2. Stop the background monitor:**

```bash
proxy-monitor-stop
```

**3. Remove the configuration files:**

```bash
rm -rf ~/.config/wsl-v2ray-proxy
rm -rf ~/.local/state/wsl-v2ray-proxy
```

Open a new WSL terminal to complete the removal.

## 🤝 Contributing

Contributions are welcome! ❤️

If you have an idea, find a bug, or want to improve the project:

- 🐛 Open an issue.
- 💡 Suggest a feature.
- 🔧 Submit a pull request.

Let's make proxy management in WSL easier for everyone!

## 📄 License

This project is licensed under the [MIT License](LICENSE).

---

<p align="center">
  Made with ❤️ for the WSL community
  <br/>
  ⭐ If you find this project useful, consider giving it a star!
</p>
