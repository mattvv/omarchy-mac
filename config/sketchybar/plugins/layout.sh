#!/usr/bin/env bash
source "$HOME/.config/sketchybar/theme.sh" 2>/dev/null
ACCENT=${ACCENT:-0xff798186}
MUTED=${MUTED:-0xff4b4e55}
AS=/opt/homebrew/bin/aerospace

CUR=$("$AS" list-windows --focused --format '%{window-layout}' </dev/null 2>/dev/null | head -1)
# A floating window has no tiling layout of its own; use the workspace's.
[ "$CUR" = floating ] && CUR=$("$AS" list-workspaces --focused --format '%{workspace-root-container-layout}' </dev/null 2>/dev/null)
[ -n "$CUR" ] || CUR=$(cat "$HOME/.cache/omarchy-layout" 2>/dev/null)
WS=$("$AS" list-workspaces --focused </dev/null 2>/dev/null)
grep -qxF "$WS" "$HOME/.cache/aerospace-master-workspaces" 2>/dev/null && CUR=master

pgrep -ax rift >/dev/null && CUR=$("$(dirname "$0")/rift_state.py" layout)

case "$CUR" in
  master|master_stack)                 sketchybar --set "$NAME" icon="" label="master"    icon.color=$ACCENT ;;
  scrolling)              sketchybar --set "$NAME" icon="󰓪" label="scrolling" icon.color=$ACCENT ;;
  tabs|stack)                   sketchybar --set "$NAME" icon="󰓩" label="tabs"      icon.color=$ACCENT ;;
  h_accordion|v_accordion|accordion)
                          sketchybar --set "$NAME" icon="󰅪" label="accordion" icon.color=$MUTED ;;
  *)                      sketchybar --set "$NAME" icon="󰕰" label="dwindle"   icon.color=$MUTED ;;
esac
