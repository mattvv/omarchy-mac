#!/usr/bin/env bash
# Is this Mac's install healthy? Read-only. Exit 1 if anything failed.
export PATH="/opt/homebrew/bin:$PATH"
fail=0
ok()   { printf '  \033[32mok\033[0m   %s\n' "$1"; }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=1; }
note() { printf '  \033[33mnote\033[0m %s\n' "$1"; }
P="$HOME/.config/sketchybar/plugins-omarchy"

echo "tools"
for t in sketchybar aerospace rift rift-cli riftborders borders SwitchAudioSource blueutil jq; do
  command -v $t >/dev/null && ok "$t" || bad "$t is not installed"
done
echo "window manager"
wm=$("$HOME/.local/bin/wm-switch" status)
if [ "$wm" = rift ]; then
  [ "$(rift-cli query displays 2>/dev/null | jq 'any(.[]; .is_active_space)')" = true ] \
    && ok "Rift is managing windows" || bad "Rift is running but not managing (Accessibility?)"
  pgrep -x AeroSpace >/dev/null && bad "AeroSpace is running too" || ok "AeroSpace is not competing"
  pgrep -x riftborders >/dev/null && ok "riftborders" || bad "riftborders is not running"
else
  aerospace list-workspaces --focused </dev/null >/dev/null 2>&1 && ok "AeroSpace is managing windows" \
    || bad "AeroSpace is not responding (Accessibility?)"
fi
case "$(aerospace --version </dev/null 2>/dev/null)" in
  *SNAPSHOT*) note "AeroSpace is the source-built scrolling fork; Rift replaces it (bin/revert-aerospace-fork.sh)" ;;
esac
echo "bar"
items=$(sketchybar --query bar 2>/dev/null | jq -r '.items[]')
for i in space.1 layout clock battery lid volume volume.pin wifi unifi bluetooth; do
  grep -qx "$i" <<< "$items" && ok "$i" || bad "bar item $i is missing"
done
[ -d "/Applications/UniFi Endpoint.app" ] || note "UniFi Endpoint is not installed, so its icon stays hidden"
echo "scripts under a GUI launch's bare environment"
for s in "unifi.sh status" "lid.sh status"; do
  out=$(env -i HOME="$HOME" PATH=/usr/bin:/bin /bin/bash "$P/"${s% *} ${s#* } 2>&1) && [ -n "$out" ] \
    && ok "$s: $out" || bad "$s: $out"
done
echo "windows"
[ "$(defaults read -g NSConvolutionOverride1 2>/dev/null)" = 1 ] && ok "square windows on (apps pick it up when reopened)" \
  || note "square windows are off (needs macOS 26.5+)"
echo "this Mac"; sed -n 's/^\([A-Z]\)/  \1/p' "$HOME/.config/omarchy-mac/machine.env" 2>/dev/null || bad "no machine.env"
[ $fail = 0 ] && echo "all good" || echo "problems found"
exit $fail
