
#!/usr/bin/env bash
set -Eeuo pipefail

# WSL V2Ray Proxy - Auto Monitor Installer
# Default SOCKS5 port: 10808

BASE="$HOME/.config/wsl-v2ray-proxy"
STATE="$HOME/.local/state/wsl-v2ray-proxy"
BASHRC="$HOME/.bashrc"

mkdir -p "$BASE" "$STATE"
touch "$BASHRC"

# Backup existing bashrc
cp -a "$BASHRC" "$BASHRC.backup.$(date +%Y%m%d-%H%M%S)"

# --------------------------------------------------
# Background monitor
# --------------------------------------------------

cat > "$BASE/monitor.sh" <<'MONITOR_EOF'
#!/usr/bin/env bash
set -u

PORT="${1:-10808}"
STATE_FILE="$2"
LOCK_FILE="$3"
PID_FILE="$4"

mkdir -p "$(dirname "$STATE_FILE")"

# Prevent multiple monitor instances
exec 9>"$LOCK_FILE"
flock -n 9 || exit 0

echo $$ > "$PID_FILE"

cleanup() {
    rm -f "$PID_FILE"
    exit 0
}
trap cleanup TERM INT

while true; do
    HOST=$(ip -4 route show default 2>/dev/null |
        awk '$1 == "default" {print $3; exit}')

    STATUS="OFF"

    if [[ -n "$HOST" ]] &&
       timeout 2 bash -c \
       'exec 3<>"/dev/tcp/$1/$2"' _ "$HOST" "$PORT" \
       >/dev/null 2>&1; then
        STATUS="ON"
    else
        HOST=""
    fi

    NEW_STATE="${STATUS}|${HOST}|${PORT}"
    OLD_STATE=""

    [[ -f "$STATE_FILE" ]] &&
        OLD_STATE=$(cat "$STATE_FILE" 2>/dev/null || true)

    # Write only when status changes
    if [[ "$NEW_STATE" != "$OLD_STATE" ]]; then
        TEMP_FILE="${STATE_FILE}.tmp.$$"
        printf '%s\n' "$NEW_STATE" > "$TEMP_FILE"
        mv -f "$TEMP_FILE" "$STATE_FILE"
    fi

    sleep 3
done
MONITOR_EOF

chmod 700 "$BASE/monitor.sh"

# --------------------------------------------------
# Shell integration
# --------------------------------------------------

cat > "$BASE/proxy.sh" <<'PROXY_EOF'
#!/usr/bin/env bash

: "${WSL_V2RAY_PORT:=10808}"
export WSL_V2RAY_PORT

_WSL_PROXY_DIR="$HOME/.config/wsl-v2ray-proxy"
_WSL_PROXY_STATE="$HOME/.local/state/wsl-v2ray-proxy/state"
_WSL_PROXY_LOCK="$HOME/.local/state/wsl-v2ray-proxy/monitor.lock"
_WSL_PROXY_PID="$HOME/.local/state/wsl-v2ray-proxy/monitor.pid"
_WSL_PROXY_MONITOR="$_WSL_PROXY_DIR/monitor.sh"

_wsl_proxy_clear() {
    unset ALL_PROXY all_proxy
    unset HTTP_PROXY HTTPS_PROXY
    unset http_proxy https_proxy
}

wsl_v2ray_start_monitor() {
    mkdir -p "$(dirname "$_WSL_PROXY_STATE")"

    nohup bash "$_WSL_PROXY_MONITOR" \
        "$WSL_V2RAY_PORT" \
        "$_WSL_PROXY_STATE" \
        "$_WSL_PROXY_LOCK" \
        "$_WSL_PROXY_PID" \
        >/dev/null 2>&1 </dev/null &
}

wsl_v2ray_sync() {
    # Respect manual override in this shell
    if [[ "${WSL_V2RAY_MANUAL_OFF:-0}" == "1" ]]; then
        _wsl_proxy_clear
        return
    fi

    local status host port

    if [[ -f "$_WSL_PROXY_STATE" ]]; then
        IFS='|' read -r status host port \
            < "$_WSL_PROXY_STATE" || true
    else
        status=""
    fi

    if [[ "$status" == "ON" && -n "$host" ]]; then
        local proxy="socks5h://${host}:${port}"

        export ALL_PROXY="$proxy"
        export all_proxy="$proxy"
        export HTTP_PROXY="$proxy"
        export HTTPS_PROXY="$proxy"
        export http_proxy="$proxy"
        export https_proxy="$proxy"
    else
        _wsl_proxy_clear
    fi
}

proxy-on() {
    unset WSL_V2RAY_MANUAL_OFF
    wsl_v2ray_start_monitor
    wsl_v2ray_sync
    echo "[Proxy] Automatic detection enabled."
}

proxy-off() {
    export WSL_V2RAY_MANUAL_OFF=1
    _wsl_proxy_clear
    echo "[Proxy] Disabled in this shell."
}

proxy-auto() {
    unset WSL_V2RAY_MANUAL_OFF
    wsl_v2ray_start_monitor
    wsl_v2ray_sync
    echo "[Proxy] Automatic mode enabled."
}

proxy-status() {
    local status host port

    if [[ -f "$_WSL_PROXY_STATE" ]]; then
        IFS='|' read -r status host port \
            < "$_WSL_PROXY_STATE" || true
    else
        status="UNKNOWN"
    fi

    echo "Monitor: $( [[ -f "$_WSL_PROXY_PID" ]] && echo Running || echo Starting )"
    echo "V2Ray: ${status:-UNKNOWN}"
    echo "Windows Gateway: ${host:-Not detected}"
    echo "SOCKS5 Port: ${port:-$WSL_V2RAY_PORT}"
    echo "Current Proxy: ${ALL_PROXY:-Not set}"
    echo "Manual Override: ${WSL_V2RAY_MANUAL_OFF:-0}"
}

proxy-monitor-stop() {
    if [[ -f "$_WSL_PROXY_PID" ]]; then
        local pid
        pid=$(cat "$_WSL_PROXY_PID")

        if [[ "$pid" =~ ^[0-9]+$ ]] &&
           [[ -r "/proc/$pid/cmdline" ]] &&
           tr '\0' ' ' < "/proc/$pid/cmdline" |
             grep -Fq "$_WSL_PROXY_MONITOR"; then
            kill "$pid" 2>/dev/null || true
            echo "[Monitor] Stop requested."
        else
            rm -f "$_WSL_PROXY_PID"
            echo "[Monitor] No active monitor found."
        fi
    else
        echo "[Monitor] Not running."
    fi
}

# Start monitor and apply current state
wsl_v2ray_start_monitor
wsl_v2ray_sync

# Refresh shell environment whenever a new prompt is displayed
if [[ $- == *i* ]]; then
    case ";${PROMPT_COMMAND[*]:-};" in
        *";wsl_v2ray_sync;"*) ;;
        *)
            PROMPT_COMMAND="${PROMPT_COMMAND:+$PROMPT_COMMAND; }wsl_v2ray_sync"
            ;;
    esac
fi
PROXY_EOF

chmod 600 "$BASE/proxy.sh"

# --------------------------------------------------
# Update .bashrc without duplicate blocks
# --------------------------------------------------

sed -i \
    '/^# >>> WSL V2Ray Proxy >>>$/,/^# <<< WSL V2Ray Proxy <<</d' \
    "$BASHRC"

cat >> "$BASHRC" <<'BASHRC_EOF'

# >>> WSL V2Ray Proxy >>>
if [[ $- == *i* ]] && [[ -r "$HOME/.config/wsl-v2ray-proxy/proxy.sh" ]]; then
    source "$HOME/.config/wsl-v2ray-proxy/proxy.sh"
fi
# <<< WSL V2Ray Proxy <<<
BASHRC_EOF

# Load configuration immediately in current terminal
source "$BASE/proxy.sh"

echo
echo "======================================"
echo " WSL V2Ray Proxy Auto Monitor installed"
echo "======================================"
echo
echo "Monitor interval: 3 seconds"
echo "SOCKS5 port: 10808"
echo
echo "Commands:"
echo "  proxy-status        Show current status"
echo "  proxy-on            Enable automatic mode"
echo "  proxy-off           Disable proxy in this shell"
echo "  proxy-auto          Return to automatic mode"
echo "  proxy-monitor-stop  Stop background monitor"
echo
echo "Installation completed."

