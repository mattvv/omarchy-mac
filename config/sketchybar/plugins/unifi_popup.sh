#!/usr/bin/env bash
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
DIR="$HOME/.config/sketchybar/plugins-omarchy"
"$DIR/popup_close.sh"
read -r app wifi vpn <<< "$("$DIR/unifi.sh" status)"
[ "$app" = stopped ] && wifi="app not running"
sketchybar --set unifi.wifi label="UniFi Wi-Fi: $wifi" \
           --set unifi.vpn  label="UniFi VPN: $vpn" \
           --set unifi popup.drawing=toggle
