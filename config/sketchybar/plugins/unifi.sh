#!/usr/bin/env bash
# UniFi Endpoint status. Hidden when the app is not installed.
#   unifi.sh          update the bar item (also the sketchybar event handler)
#   unifi.sh status   print "<app> <wifi> <vpn>" and exit
#
# macOS redacts the SSID for scripts, so Wi-Fi state comes from the app's own log.
# The VPN is a system-managed tunnel, so scutil reports it directly.
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
APP="${UNIFI_APP:-/Applications/UniFi Endpoint.app}"
LOG_DIR="${UNIFI_LOG_DIR:-$HOME/Library/Logs/com.ui.uid.standard-desktop}"

wifi_state() {
  local log line
  log=$(ls -t "$LOG_DIR"/*.log 2>/dev/null | head -1)
  [ -n "$log" ] || { echo unknown; return; }
  line=$(grep -aE '\[UID-WiFi\]( card state .* -> |: Status [0-9])' "$log" | tail -1)
  case "$line" in
    *"-> connected"*|*": Status 2"*) echo connected ;;
    *"-> connecting"*)               echo connecting ;;
    "")                              echo unknown ;;
    *)                               echo disconnected ;;
  esac
}

vpn_state() {
  local list
  list=$(scutil --nc list 2>/dev/null | grep -F 'com.ui.uid')
  case "$list" in
    *"(Connected)"*)  echo connected ;;
    *"(Connecting)"*) echo connecting ;;
    *)                echo disconnected ;;
  esac
}

status() {
  [ -d "$APP" ] || { echo "missing disconnected disconnected"; return; }
  pgrep -x "UniFi Endpoint" >/dev/null || { echo "stopped disconnected $(vpn_state)"; return; }
  echo "running $(wifi_state) $(vpn_state)"
}

if [ "$1" = status ]; then status; exit 0; fi

NAME="${NAME:-unifi}"
if [ "$SENDER" = "mouse.exited.global" ] || [ "$SENDER" = "mouse.exited" ]; then
  sketchybar --set "$NAME" popup.drawing=off
  exit 0
fi

# Remember whether the app's panel is open before a click can dismiss it (unifi_click.sh).
if [ "$SENDER" = "mouse.entered" ]; then
  STATE="${TMPDIR:-/tmp}/omarchy-unifi-panel-open"
  n=$(osascript -e 'tell application "System Events" to count pop overs of menu bar item 1 of menu bar 2 of (first process whose bundle identifier is "com.ui.uid.standard-desktop")' 2>/dev/null)
  if [ "${n:-0}" -gt 0 ]; then touch "$STATE"; else rm -f "$STATE"; fi
  exit 0
fi

source "$HOME/.config/sketchybar/theme.sh" 2>/dev/null
ACCENT=${ACCENT:-0xff798186}
MUTED=${MUTED:-0xff4b4e55}

read -r app wifi vpn <<< "$(status)"
if [ "$app" = missing ]; then
  sketchybar --set "$NAME" drawing=off
elif [ "$vpn" = connected ]; then
  sketchybar --set "$NAME" drawing=on icon="󰦝" icon.color=$ACCENT   # shield-lock
elif [ "$wifi" = connected ]; then
  sketchybar --set "$NAME" drawing=on icon="󰕥" icon.color=$ACCENT   # shield-check
else
  sketchybar --set "$NAME" drawing=on icon="󰒘" icon.color=$MUTED    # shield
fi
