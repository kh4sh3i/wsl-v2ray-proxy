#!/usr/bin/env bash
set -Eeuo pipefail

# WSL V2Ray Proxy - SOCKS5 to HTTP bridge for clients such as MiniMax Code.
# Windows V2RayN SOCKS5 default: 10808
# Local HTTP proxy exposed to WSL applications: 127.0.0.1:8118 (Privoxy)

BASE="$HOME/.config/wsl-v2ray-proxy"
STATE="$HOME/.local/state/wsl-v2ray-proxy"
BASHRC="$HOME/.bashrc"
SOCKS_PORT="${WSL_V2RAY_PORT:-10808}"
HTTP_PORT="${WSL_HTTP_PROXY_PORT:-8118}"

say() { printf '\n[WSL V2Ray Proxy] %s\n' "$*"; }

if ! command -v sudo >/dev/null 2>&1; then
    echo "Error: sudo is required to install Privoxy." >&2
    exit 1
fi

say "Installing Privoxy (required for SOCKS5-to-HTTP conversion)..."
sudo apt-get update
sudo apt-get install -y privoxy

# Disable Ubuntu's default Privoxy service.
# The WSL V2Ray Proxy monitor manages its own Privoxy instance.
say "Disabling the default system Privoxy service..."

if command -v systemctl >/dev/null 2>&1; then
    sudo systemctl disable --now privoxy.service 2>/dev/null || true
fi

# Fallback for systems where systemd service management is unavailable.
if command -v service >/dev/null 2>&1; then
    sudo service privoxy stop 2>/dev/null || true
fi

say "Default Privoxy service disabled."

mkdir -p "$BASE" "$STATE"
touch "$BASHRC"
cp -a "$BASHRC" "$BASHRC.backup.$(date +%Y%m%d-%H%M%S)"

# Stop the previous monitor safely, if it is still running.
OLD_PID_FILE="$STATE/monitor.pid"
if [[ -r "$OLD_PID_FILE" ]]; then
    old_pid=$(cat "$OLD_PID_FILE" 2>/dev/null || true)
    if [[ "$old_pid" =~ ^[0-9]+$ ]] && [[ -r "/proc/$old_pid/cmdline" ]] && \
       tr '\0' ' ' < "/proc/$old_pid/cmdline" | grep -Fq "$BASE/monitor.sh"; then
        kill "$old_pid" 2>/dev/null || true
        for _ in {1..10}; do
            kill -0 "$old_pid" 2>/dev/null || break
            sleep 0.2
        done
    fi
fi

cat > "$BASE/monitor.sh" <<'MONITOR_EOF'
#!/usr/bin/env bash
set -u
SOCKS_PORT="${1:-10808}"
HTTP_PORT="${2:-8118}"
STATE_FILE="$3"
LOCK_FILE="$4"
PID_FILE="$5"
CONFIG_FILE="$6"
LOG_FILE="$7"

mkdir -p "$(dirname "$STATE_FILE")" "$(dirname "$CONFIG_FILE")" "$(dirname "$LOG_FILE")"
exec 9>"$LOCK_FILE"
flock -n 9 || exit 0
printf '%s\n' "$$" > "$PID_FILE"
PRIVOXY_PID=""
ACTIVE_HOST=""

stop_privoxy() {
    if [[ -n "$PRIVOXY_PID" ]] && kill -0 "$PRIVOXY_PID" 2>/dev/null; then
        kill "$PRIVOXY_PID" 2>/dev/null || true
        wait "$PRIVOXY_PID" 2>/dev/null || true
    fi
    PRIVOXY_PID=""
}

write_state() {
    local value="$1" host="$2"
    local tmp="${STATE_FILE}.tmp.$$"
    printf '%s|%s|%s|%s\n' "$value" "$host" "$SOCKS_PORT" "$HTTP_PORT" > "$tmp"
    mv -f "$tmp" "$STATE_FILE"
}

cleanup() {
    stop_privoxy
    write_state OFF ""
    rm -f "$PID_FILE"
    exit 0
}
trap cleanup TERM INT HUP

while true; do
    HOST=$(ip -4 route show default 2>/dev/null | awk '$1 == "default" {print $3; exit}')
    SOCKS_UP=0
    if [[ -n "$HOST" ]] && timeout 2 bash -c 'exec 3<>"/dev/tcp/$1/$2"' _ "$HOST" "$SOCKS_PORT" >/dev/null 2>&1; then
        SOCKS_UP=1
    fi

    if [[ "$SOCKS_UP" == 1 ]]; then
        if [[ "$HOST" != "$ACTIVE_HOST" ]] || [[ -z "$PRIVOXY_PID" ]] || ! kill -0 "$PRIVOXY_PID" 2>/dev/null; then
            stop_privoxy
            cat > "$CONFIG_FILE" <<EOF
confdir /etc/privoxy
logdir /tmp
logfile $LOG_FILE
actionsfile match-all.action
actionsfile default.action
filterfile default.filter
listen-address 127.0.0.1:$HTTP_PORT
toggle 1
enable-remote-toggle 0
enable-edit-actions 0
buffer-limit 4096
forward-socks5t / $HOST:$SOCKS_PORT .
EOF
            privoxy --no-daemon "$CONFIG_FILE" >> "$LOG_FILE" 2>&1 &
            PRIVOXY_PID=$!
            ACTIVE_HOST="$HOST"
            # Give Privoxy a moment to bind its local port.
            sleep 1
        fi

        if [[ -n "$PRIVOXY_PID" ]] && kill -0 "$PRIVOXY_PID" 2>/dev/null; then
            write_state ON "$HOST"
        else
            stop_privoxy
            ACTIVE_HOST=""
            write_state OFF ""
        fi
    else
        stop_privoxy
        ACTIVE_HOST=""
        write_state OFF ""
    fi
    sleep 3
done
MONITOR_EOF
chmod 700 "$BASE/monitor.sh"

cat > "$BASE/proxy.sh" <<'PROXY_EOF'
#!/usr/bin/env bash
: "${WSL_V2RAY_PORT:=10808}"
: "${WSL_HTTP_PROXY_PORT:=8118}"
export WSL_V2RAY_PORT WSL_HTTP_PROXY_PORT
_WSL_PROXY_DIR="$HOME/.config/wsl-v2ray-proxy"
_WSL_PROXY_STATE="$HOME/.local/state/wsl-v2ray-proxy/state"
_WSL_PROXY_LOCK="$HOME/.local/state/wsl-v2ray-proxy/monitor.lock"
_WSL_PROXY_PID="$HOME/.local/state/wsl-v2ray-proxy/monitor.pid"
_WSL_PROXY_CONFIG="$HOME/.config/wsl-v2ray-proxy/privoxy.conf"
_WSL_PROXY_LOG="$HOME/.local/state/wsl-v2ray-proxy/privoxy.log"
_WSL_PROXY_MONITOR="$_WSL_PROXY_DIR/monitor.sh"

_wsl_proxy_clear() {
    unset ALL_PROXY all_proxy HTTP_PROXY HTTPS_PROXY http_proxy https_proxy
}

wsl_v2ray_start_monitor() {
    mkdir -p "$(dirname "$_WSL_PROXY_STATE")"
    nohup bash "$_WSL_PROXY_MONITOR" \
        "$WSL_V2RAY_PORT" "$WSL_HTTP_PROXY_PORT" \
        "$_WSL_PROXY_STATE" "$_WSL_PROXY_LOCK" "$_WSL_PROXY_PID" \
        "$_WSL_PROXY_CONFIG" "$_WSL_PROXY_LOG" \
        >/dev/null 2>&1 </dev/null &
}

wsl_v2ray_sync() {
    if [[ "${WSL_V2RAY_MANUAL_OFF:-0}" == "1" ]]; then
        _wsl_proxy_clear
        return
    fi
    local status host socks_port http_port
    if [[ -f "$_WSL_PROXY_STATE" ]]; then
        IFS='|' read -r status host socks_port http_port < "$_WSL_PROXY_STATE" || true
    else
        status=""
    fi
    if [[ "$status" == "ON" ]] && [[ -n "$host" ]]; then
        local proxy="http://127.0.0.1:${http_port:-$WSL_HTTP_PROXY_PORT}"
        export ALL_PROXY="$proxy" all_proxy="$proxy"
        export HTTP_PROXY="$proxy" HTTPS_PROXY="$proxy"
        export http_proxy="$proxy" https_proxy="$proxy"
    else
        _wsl_proxy_clear
    fi
}

proxy-on() {
    unset WSL_V2RAY_MANUAL_OFF
    wsl_v2ray_start_monitor
    echo "[Proxy] Automatic detection enabled."
}
proxy-auto() {
    unset WSL_V2RAY_MANUAL_OFF
    wsl_v2ray_start_monitor
    echo "[Proxy] Automatic mode enabled."
}
proxy-off() {
    export WSL_V2RAY_MANUAL_OFF=1
    _wsl_proxy_clear
    echo "[Proxy] Disabled in this shell."
}
proxy-status() {
    local status host socks_port http_port
    if [[ -f "$_WSL_PROXY_STATE" ]]; then
        IFS='|' read -r status host socks_port http_port < "$_WSL_PROXY_STATE" || true
    else
        status="UNKNOWN"
    fi
    echo "Monitor: $( [[ -r "$_WSL_PROXY_PID" ]] && kill -0 "$(cat "$_WSL_PROXY_PID")" 2>/dev/null && echo Running || echo Not running )"
    echo "V2Ray SOCKS5: ${status:-UNKNOWN}"
    echo "Windows Gateway: ${host:-Not detected}"
    echo "SOCKS5 Port: ${socks_port:-$WSL_V2RAY_PORT}"
    echo "Local HTTP Proxy: 127.0.0.1:${http_port:-$WSL_HTTP_PROXY_PORT}"
    echo "Current Proxy: ${ALL_PROXY:-Not set}"
    echo "Manual Override: ${WSL_V2RAY_MANUAL_OFF:-0}"
}
proxy-monitor-stop() {
    if [[ -r "$_WSL_PROXY_PID" ]]; then
        local pid
        pid=$(cat "$_WSL_PROXY_PID")
        if [[ "$pid" =~ ^[0-9]+$ ]] && [[ -r "/proc/$pid/cmdline" ]] && \
           tr '\0' ' ' < "/proc/$pid/cmdline" | grep -Fq "$_WSL_PROXY_MONITOR"; then
            kill "$pid" 2>/dev/null || true
            echo "[Monitor] Stop requested."
        else
            rm -f "$_WSL_PROXY_PID"
            echo "[Monitor] Not running."
        fi
    else
        echo "[Monitor] Not running."
    fi
}

wsl_v2ray_start_monitor
wsl_v2ray_sync
if [[ $- == *i* ]]; then
    case ";${PROMPT_COMMAND[*]:-};" in
        *";wsl_v2ray_sync;"*) ;;
        *) PROMPT_COMMAND="${PROMPT_COMMAND:+$PROMPT_COMMAND; }wsl_v2ray_sync" ;;
    esac
fi
PROXY_EOF
chmod 600 "$BASE/proxy.sh"

# Replace only this installer's managed .bashrc block.
sed -i '/^# >>> WSL V2Ray Proxy >>>$/,/^# <<< WSL V2Ray Proxy <<</d' "$BASHRC"
cat >> "$BASHRC" <<'BASHRC_EOF'

# >>> WSL V2Ray Proxy >>>
if [[ $- == *i* ]] && [[ -r "$HOME/.config/wsl-v2ray-proxy/proxy.sh" ]]; then
    source "$HOME/.config/wsl-v2ray-proxy/proxy.sh"
fi
# <<< WSL V2Ray Proxy <<<
BASHRC_EOF

# Load in this terminal too, then wait briefly for initial detection.
source "$BASE/proxy.sh"
sleep 1
wsl_v2ray_sync

say "Installation completed."
echo "V2Ray SOCKS5 on Windows: $SOCKS_PORT"
echo "Local HTTP proxy for applications: http://127.0.0.1:$HTTP_PORT"
echo "Privoxy converts HTTP proxy requests to the Windows SOCKS5 proxy."
echo
echo "Commands: proxy-status | proxy-on | proxy-off | proxy-auto | proxy-monitor-stop"
echo "Run: proxy-status"
