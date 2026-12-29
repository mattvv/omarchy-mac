#!/usr/bin/env bash
# Lid button: red while closing the lid will NOT put this Mac to sleep.
#   lid.sh          update the item (also the sketchybar event handler)
#   lid.sh click    left click toggles, right click shows the details
#   lid.sh status   print "<sleeps|awake|nolid> <on|off> <ac|battery> <other holders>"
#
# The hold is `caffeinate -s`: macOS honours it on AC power only, so a forgotten switch
# cannot keep an unplugged laptop running in a bag. The colour is the kernel's own answer
# (AppleClamshellCausesSleep), not our switch, because other apps can hold it too.
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
STATE="$HOME/.local/state/omarchy-mac"
WANT="$STATE/lid-awake"          # exists = switched on; survives a reboot
PIDFILE="$STATE/lid-awake.pid"
RED=0xffff4d4f

holding() {
  local pid; pid=$(cat "$PIDFILE" 2>/dev/null)
  [ -n "$pid" ] && [ "$(ps -o command= -p "$pid" 2>/dev/null)" = "caffeinate -s" ]
}
ensure() {   # make the process match the switch
  mkdir -p "$STATE"
  if [ -e "$WANT" ]; then
    holding || { nohup caffeinate -s >/dev/null 2>&1 & echo $! > "$PIDFILE"; }
  elif holding; then
    kill "$(cat "$PIDFILE")"; rm -f "$PIDFILE"
  fi
}
lid() {
  case "${LID_FLAG-$(ioreg -r -k AppleClamshellState -d 1 | awk -F'= ' '/AppleClamshellCausesSleep/{print $2}')}" in
    Yes) echo sleeps ;; No) echo awake ;; *) echo nolid ;;
  esac
}
others() {   # apps other than us that keep the Mac awake with the lid shut
  local own; own=$(cat "$PIDFILE" 2>/dev/null)
  pmset -g assertions | awk -v own="${own:-none}" '
    /^ +pid [0-9]+\(/ { split($2,a,"("); keep = (/PreventSystemSleep named/ && a[1] != own); if (keep) p[a[1]]=a[1]; cur=a[1] }
    keep && /Created for PID/ { gsub(/[^0-9]/,"",$4); p[cur]=$4 }
    END { for (k in p) print p[k] }' | sort -u | while read -r pid; do
      basename "$(ps -o comm= -p "$pid" 2>/dev/null)" 2>/dev/null
    done | sort -u | paste -sd, -
}
power() { pmset -g batt | grep -q "AC Power" && echo ac || echo battery; }
status() { echo "$(lid) $([ -e "$WANT" ] && echo on || echo off) $(power) $(others)"; }

paint() {
  source "$HOME/.config/sketchybar/theme.sh" 2>/dev/null
  case "$(lid)" in
    nolid) sketchybar --set lid drawing=off ;;
    awake) sketchybar --set lid drawing=on icon.color=$RED ;;
    *)     sketchybar --set lid drawing=on icon.color=${ACCENT:-0xff798186} ;;
  esac
}
details() {
  local lid want power who why
  read -r lid want power who <<< "$(status)"
  if [ "$want" = on ] && [ "$power" = battery ]; then why="Stay awake: on, waiting for power"
  else why="Stay awake when plugged in: $want"; fi
  sketchybar --set lid.state label="Lid closed: $([ "$lid" = awake ] && echo "stays awake" || echo "sleeps")" \
             --set lid.want label="$why" \
             --set lid.who drawing=$([ -n "$who" ] && echo on || echo off) label="Also kept awake by: $who"
}

case "${1:-}" in
  status) status; exit 0 ;;
  click)
    if [ "$BUTTON" = right ]; then
      "$(dirname "$0")/popup_close.sh"; details; sketchybar --set lid popup.drawing=toggle; exit 0
    fi
    if [ -e "$WANT" ]; then rm -f "$WANT"; else mkdir -p "$STATE"; touch "$WANT"; fi
    ensure; sleep 0.6; paint
    # Switched off but still red: say who is responsible instead of looking broken.
    if [ ! -e "$WANT" ] && [ "$(lid)" = awake ]; then
      "$(dirname "$0")/popup_close.sh"; details; sketchybar --set lid popup.drawing=on
    else
      details; sketchybar --set lid popup.drawing=off
    fi
    exit 0 ;;
esac
if [ "$SENDER" = "mouse.exited.global" ]; then sketchybar --set lid popup.drawing=off; exit 0; fi
ensure; paint
