#!/usr/bin/env bash
# Upgrade a pretend Mac from an old version, in a throwaway HOME. System commands are stubs,
# so nothing on this Mac changes. Usage: script/test-upgrade.sh [old-ref]
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"; OLD="${1:-origin/main}"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; H="$T/home"; fail=0
check() { if eval "$2"; then printf '  \033[32mok\033[0m   %s\n' "$1"; else printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=1; fi; }

mkdir -p "$T/bin" "$T/old" "$H"/.config/{ghostty,sketchybar/plugins-omarchy} "$H"/.local/{bin,share/omarchy-mac,state/omarchy-mac}
for c in brew sketchybar borders riftborders aerospace open pkill defaults osascript codesign swiftc curl; do
  printf '#!/bin/sh\necho "%s $*" >> "%s/calls"\nexit 0\n' $c "$T" > "$T/bin/$c"; done
printf '#!/bin/sh\nexit 1\n' > "$T/bin/pgrep"; chmod +x "$T"/bin/*

# The old install, as its own install.sh laid it out, plus the user's edits.
git -C "$REPO" archive "$OLD" | tar -x -C "$T/old"
sed "s|__HOME__|$H|g" "$T/old/config/aerospace.toml" > "$H/.aerospace.toml"
cp "$T/old/config/wezterm.lua" "$H/.wezterm.lua"; cp "$T/old/config/ghostty/config" "$H/.config/ghostty/config"
cp "$T/old/config/sketchybar/sketchybarrc" "$H/.config/sketchybar/"
cp "$T"/old/config/sketchybar/plugins/* "$H/.config/sketchybar/plugins-omarchy/"; cp "$T"/old/bin/*.{sh,py} "$H/.local/bin/"
echo 'my own prompt' > "$H/.config/starship.toml"
echo '# mine' >> "$H/.config/sketchybar/plugins-omarchy/clock.sh"
echo ethereal > "$H/.local/state/omarchy-mac/current-theme"
mkdir -p "$H/.config/omarchy-mac"; echo 'EXTERNAL_DISPLAY="Test (4K) Monitor"' > "$H/.config/omarchy-mac/machine.env"

run() { env HOME="$H" PATH="$T/bin:/usr/bin:/bin:/usr/sbin:/sbin" SHELL=/bin/sh "$@"; }
echo "upgrade from $OLD"
found=$(run python3 "$REPO/script/local_changes.py")
check "finds the edited bar script and prompt" '[ "$(grep -c "clock.sh\|starship" <<< "$found")" = 2 ]'
check "calls nothing else customised"          '[ "$(wc -l <<< "$found")" -eq 2 ] || { echo "$found"; false; }'
run bash "$REPO/install.sh" > "$T/log" 2>&1; rc=$?
check "installer succeeds" '[ $rc = 0 ] || { tail -20 "$T/log"; false; }'
check "keeps the customised prompt"  'grep -q "my own prompt" "$H/.config/starship.toml" && [ -f "$H/.config/starship.toml.omarchy-new" ]'
check "replaces untouched Ghostty config" 'cmp -s "$REPO/config/ghostty/config" "$H/.config/ghostty/config"'
check "keeps the theme"              'grep -q ethereal "$H/.local/state/omarchy-mac/current-theme" && grep -q ethereal "$H/.config/sketchybar/theme.sh"'
check "backs up the edited script"   'grep -q "# mine" "$H"/.config/omarchy-mac-backup-*/plugins-omarchy/clock.sh'
check "keeps this Mac's monitor"     'grep -q "Test (4K) Monitor" "$H/.config/rift/config.toml" && grep -qF "Test \\(4K\\) Monitor" "$H/.aerospace.toml"'
check "no markers or placeholders left" '! grep -qE "^#@|__[A-Z_]+__" "$H/.config/rift/config.toml" "$H/.aerospace.toml"'
check "new pieces are installed"     '[ -x "$H/.local/bin/wm-switch" ] && [ -x "$H/.config/sketchybar/plugins-omarchy/lid.sh" ] && [ -x "$H/.config/sketchybar/plugins-omarchy/unifi.sh" ]'
run bash "$REPO/install.sh" > "$T/log2" 2>&1; rc=$?
check "running it twice is safe" '[ $rc = 0 ] && grep -q "my own prompt" "$H/.config/starship.toml"'
check "nothing looks customised afterwards" '[ "$(run python3 "$REPO/script/local_changes.py" | grep -vc starship)" = 0 ] || { run python3 "$REPO/script/local_changes.py"; false; }'
[ $fail = 0 ] && echo "all passed"; exit $fail
