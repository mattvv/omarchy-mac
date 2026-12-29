#!/usr/bin/env bash
# Omarchy SUPER+L equivalent.
#
# With the scrolling fork installed (see bin/install-aerospace-fork.sh):
#     dwindle -> scrolling -> tabs -> master -> dwindle
# On stock AeroSpace, which has no scrolling/tabs layouts:
#     dwindle -> accordion -> master -> dwindle   (accordion is the nearest analogue)
#
# "master" is Hyprland's centered master layout, emulated per workspace by
# ~/.local/bin/aerospace-master.py for workspaces listed in $MASTER_LIST.
#
# Reads the CURRENT layout from aerospace rather than a cache file: a cache
# goes stale the moment anything else changes the layout, and the cycle then
# jumps to the wrong place. `%{window-layout}` is the source of truth.
if pgrep -ax rift >/dev/null; then
  # Rift has all four natively: dwindle -> scrolling -> tabs -> master
  case "$("$(dirname "$0")/rift_state.py" layout)" in
    bsp) NEW=scrolling ;; scrolling) NEW=stack ;; stack) NEW=master_stack ;; *) NEW=bsp ;;
  esac
  /opt/homebrew/bin/rift-cli execute workspace set-layout "$NEW" >/dev/null 2>&1
  /opt/homebrew/bin/sketchybar --trigger layout_change
  exit 0
fi

AS=$(command -v aerospace || echo /opt/homebrew/bin/aerospace)
STATE="$HOME/.cache/omarchy-layout"
MASTER_LIST="$HOME/.cache/aerospace-master-workspaces"
MASTER_DAEMON="$HOME/.local/bin/aerospace-master.py"
WS=$("$AS" list-workspaces --focused </dev/null 2>/dev/null)

is_master() { grep -qxF "$WS" "$MASTER_LIST" 2>/dev/null; }
set_master() {
  touch "$MASTER_LIST"
  grep -vxF "$WS" "$MASTER_LIST" > "$MASTER_LIST.tmp"
  [ "$1" = on ] && echo "$WS" >> "$MASTER_LIST.tmp"
  mv "$MASTER_LIST.tmp" "$MASTER_LIST"
  /usr/bin/python3 "$MASTER_DAEMON" refresh
}

# The `scroll` subcommand exists only in the fork, and `layout --help` does
# not enumerate layouts -- so this is the reliable marker.
has_scrolling() { "$AS" --help </dev/null 2>&1 | grep -qE "^[[:space:]]+scroll[[:space:]]"; }

CUR=$("$AS" list-windows --focused --format '%{window-layout}' </dev/null 2>/dev/null | head -1)
# A floating window has no tiling layout of its own; use the workspace's.
[ "$CUR" = floating ] && CUR=$("$AS" list-workspaces --focused --format '%{workspace-root-container-layout}' </dev/null 2>/dev/null)
is_master && CUR=master

if has_scrolling; then
  case "$CUR" in
    master)                NEW=tiles     ;;
    h_tiles|v_tiles|tiles) NEW=scrolling ;;
    scrolling)             NEW=tabs      ;;
    *)                     NEW=master    ;;
  esac
else
  case "$CUR" in
    master)                NEW=tiles       ;;
    h_tiles|v_tiles|tiles) NEW=h_accordion ;;
    *)                     NEW=master      ;;
  esac
fi

if [ "$NEW" = master ]; then
  # The daemon rebuilds the tree from a flat h_tiles root.
  "$AS" flatten-workspace-tree </dev/null >/dev/null 2>&1
  "$AS" layout h_tiles </dev/null >/dev/null 2>&1
  set_master on
  echo master > "$STATE"
  sketchybar --trigger layout_change
  exit 0
fi
if [ "$CUR" = master ]; then
  set_master off
  "$AS" flatten-workspace-tree </dev/null >/dev/null 2>&1
fi

if "$AS" layout "$NEW" </dev/null >/dev/null 2>&1; then
  echo "$NEW" > "$STATE"
else
  # `layout scrolling` is rejected unless the focused node is the root
  # container; fall back rather than record a state we are not in.
  "$AS" layout tiles </dev/null >/dev/null 2>&1 && echo tiles > "$STATE"
fi
sketchybar --trigger layout_change
