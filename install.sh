#!/usr/bin/env bash
# Install the Omarchy-flavoured macOS setup. Idempotent: safe to re-run.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP="$HOME/.config/omarchy-mac-backup-$(date +%Y%m%d-%H%M%S)"

say() { printf '\033[1;36m==>\033[0m %s\n' "$1"; }

[ "$(uname -s)" = "Darwin" ] || { echo "macOS only."; exit 1; }
command -v brew >/dev/null || { echo "Homebrew required: https://brew.sh"; exit 1; }

say "Installing dependencies"
brew tap FelixKratz/formulae >/dev/null 2>&1 || true
brew tap nikitabobko/tap     >/dev/null 2>&1 || true
# Newer Homebrew refuses to load formulae from a tap until it is trusted, and
# the `|| true` below would swallow that -- sketchybar, borders and aerospace
# would silently not install. Older Homebrew has no `trust`; skip it there.
if brew help trust >/dev/null 2>&1; then
  brew trust felixkratz/formulae >/dev/null
  brew trust nikitabobko/tap     >/dev/null
  brew tap acsandmann/tap        >/dev/null 2>&1 || true
  brew trust --formula acsandmann/tap/rift acsandmann/tap/riftborders >/dev/null
else
  brew tap acsandmann/tap        >/dev/null 2>&1 || true
fi
brew install --quiet sketchybar borders displayplacer blueutil || true
brew install --cask --quiet aerospace ghostty font-hack-nerd-font || true
brew install --quiet starship switchaudio-osx || true
# Rift is the window manager; AeroSpace stays installed as the login default and fallback.
brew install --quiet acsandmann/tap/rift acsandmann/tap/riftborders || true

say "Backing up existing config to $BACKUP"
mkdir -p "$BACKUP"
for f in "$HOME/.aerospace.toml" "$HOME/.wezterm.lua" \
         "$HOME/.config/ghostty/config" "$HOME/.config/sketchybar/sketchybarrc" \
         "$HOME/.config/starship.toml" "$HOME/.config/rift/config.toml"; do
  [ -f "$f" ] && cp "$f" "$BACKUP/$(basename "$(dirname "$f")")-$(basename "$f")" 2>/dev/null || true
done
for d in "$HOME/.config/sketchybar/plugins-omarchy" "$HOME/.local/share/omarchy-mac/menu.jsonc"; do
  [ -e "$d" ] && cp -R "$d" "$BACKUP/" 2>/dev/null || true
done
mkdir -p "$BACKUP/bin"
for f in "$REPO"/bin/*; do
  [ -f "$HOME/.local/bin/$(basename "$f")" ] && cp "$HOME/.local/bin/$(basename "$f")" "$BACKUP/bin/" || true
done

# Terminal and prompt configs are things people make their own. Replace one only if it is a
# version this repo shipped; otherwise leave it and put ours beside it.
place() {  # repo-path destination
  if [ -f "$2" ] && python3 "$REPO/script/local_changes.py" is "$1"; then
    cp "$REPO/$1" "$2.omarchy-new"
    echo "  kept your customised $2 (ours: $2.omarchy-new)"
  else
    cp "$REPO/$1" "$2"
  fi
}

say "Installing config (substituting \$HOME)"
mkdir -p "$HOME/.config/ghostty" "$HOME/.config/sketchybar/plugins-omarchy"
mkdir -p "$HOME/.config/rift" "$HOME/.local/state/omarchy-mac"
python3 "$REPO/bin/render_config.py" detect
# Render to a temp file first: Rift watches its config and would read a half-written one.
for wm in "aerospace config/aerospace.toml $HOME/.aerospace.toml" \
          "rift config/rift/config.toml $HOME/.config/rift/config.toml"; do
  read -r kind src dst <<< "$wm"
  python3 "$REPO/bin/render_config.py" "$kind" "$REPO/$src" > "$dst.tmp" && mv "$dst.tmp" "$dst"
done
place config/wezterm.lua    "$HOME/.wezterm.lua"
place config/ghostty/config "$HOME/.config/ghostty/config"
# Starship's Jetpack preset. It only names ANSI colours, so it follows
# whatever palette theme.py last wrote into the terminal's theme file.
place config/starship.toml "$HOME/.config/starship.toml"
if [ -f "$HOME/.zshrc" ] || [ "$(basename "${SHELL:-}")" = "zsh" ]; then
  grep -q 'starship init zsh' "$HOME/.zshrc" 2>/dev/null || \
    printf '\neval "$(starship init zsh)"\n' >> "$HOME/.zshrc"
fi
cp "$REPO/config/sketchybar/sketchybarrc"  "$HOME/.config/sketchybar/sketchybarrc"
chmod +x "$HOME/.config/sketchybar/sketchybarrc"
for f in "$REPO"/config/sketchybar/plugins/*; do
  sed "s|__HOME__|$HOME|g" "$f" > "$HOME/.config/sketchybar/plugins-omarchy/$(basename "$f")"
done
chmod +x "$HOME"/.config/sketchybar/plugins-omarchy/*

say "Installing theme switcher"
mkdir -p "$HOME/.local/bin" "$HOME/.local/share/omarchy-mac"
# Everything in bin/, not just the theme scripts: menu.sh, keybindings_menu.sh
# and theme.py import or exec their siblings (menu.py, zed.py, fonts.py, ...)
# from ~/.local/bin.
for f in "$REPO"/bin/*.sh "$REPO"/bin/*.py "$REPO/bin/wm-switch"; do
  cp "$f" "$HOME/.local/bin/"
  chmod +x "$HOME/.local/bin/$(basename "$f")"
done
cp "$REPO/config/menu.jsonc" "$HOME/.local/share/omarchy-mac/menu.jsonc"
rm -rf "$HOME/.local/share/omarchy-mac/themes"
cp -R "$REPO/themes" "$HOME/.local/share/omarchy-mac/themes"

say "Building the full-screen picker"
# A minimal .app bundle rather than a bare binary: the Info.plist is what gives
# the picker a bundle id for AeroSpace to match a floating rule on, and
# LSUIElement is what keeps a full-screen overlay out of the Dock and the
# ⌘Tab switcher.
APP="$HOME/.local/share/omarchy-mac/OmarchyPicker.app"
if command -v swiftc >/dev/null 2>&1; then
  mkdir -p "$APP/Contents/MacOS"
  cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>dev.omarchy-mac.picker</string>
  <key>CFBundleName</key><string>Omarchy Picker</string>
  <key>CFBundleExecutable</key><string>omarchy-picker</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
  if swiftc -O -o "$APP/Contents/MacOS/omarchy-picker" "$REPO/bin/omarchy-picker.swift" 2>/dev/null; then
    codesign --force --sign - "$APP" >/dev/null 2>&1 || true
  else
    echo "  build failed -- the list menu will be used instead"
  fi
else
  echo "  no swiftc found (xcode-select --install) -- the list menu will be used instead"
fi

# Where this was installed from, so the Update menu can come back to it.
printf '%s\n' "$REPO" > "$HOME/.local/share/omarchy-mac/repo"

# Upgrades keep the theme you are wearing.
THEME="${OMARCHY_THEME:-$(cat "$HOME/.local/state/omarchy-mac/current-theme" 2>/dev/null || echo solitude)}"

say "Generating Raycast script commands"
python3 "$HOME/.local/bin/theme.py" raycast >/dev/null

python3 "$HOME/.local/bin/theme.py" set "$THEME" >/dev/null 2>&1 || true

say "Backgrounds"
# `theme.py set` above only pulled the first background inline. Fetch the whole
# set now so the background picker has something to show on its first open.
python3 "$HOME/.local/bin/theme.py" fetch "$THEME" 2>/dev/null || true

# Square window corners, as Omarchy draws them. macOS 26.5+; apps pick it up when reopened.
if ! defaults read -g NSConvolutionOverride1 >/dev/null 2>&1 &&
   [ "$(printf '26.5\n%s\n' "$(sw_vers -productVersion)" | sort -V | head -1)" = 26.5 ]; then
  say "Turning on square window corners"
  defaults write -g NSConvolutionOverride1 -float 1
fi

say "Freeing Cmd+Space from Spotlight (for Raycast)"
defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 64 '
<dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key>
<array><integer>32</integer><integer>49</integer><integer>1048576</integer></array>
<key>type</key><string>standard</string></dict></dict>' 2>/dev/null || true
/System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u 2>/dev/null || true

# Optional: real scrolling layout (builds AeroSpace from source, needs Xcode).
# Off by default because it replaces a Homebrew-managed app with a source build.
if [ "${1:-}" = "--scrolling" ] || [ "${OMARCHY_SCROLLING:-0}" = "1" ]; then
  say "Installing the scrolling-layout fork"
  "$REPO/bin/install-aerospace-fork.sh"
fi

say "Starting services"
# Reload rather than kill-and-respawn: the replacement races sketchybar's lock
# file, loses, and leaves the old instance running with the old config.
if pgrep -x sketchybar >/dev/null 2>&1; then
  sketchybar --reload
else
  (sketchybar >/dev/null 2>&1 &)
fi
if pgrep -ax rift >/dev/null 2>&1; then
  "$HOME/.local/bin/wm-switch" borders
else
  pkill -x borders 2>/dev/null || true
  (borders >/dev/null 2>&1 &)
fi
# Freshly installed casks aren't in LaunchServices yet, so `open -a` (here and
# in every aerospace.toml app binding) can't find them. Register them first.
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
for app in /Applications/{AeroSpace,Ghostty,Raycast,Zed,Spotify}.app; do
  [ -d "$app" ] && "$LSREGISTER" -f "$app" 2>/dev/null || true
done
# Two window managers at once fight over every window.
if pgrep -ax rift >/dev/null 2>&1; then :
else
  open /Applications/AeroSpace.app 2>/dev/null || true
  sleep 1; aerospace reload-config </dev/null >/dev/null 2>&1 || true
fi

cat <<'DONE'

Installed. A few things still need YOUR hands (macOS will not let a script do them):

  1. System Settings -> Privacy & Security -> Accessibility
       enable AeroSpace   (window management)
       enable Ghostty     (its global Alt+Return hotkey)
     Then start Rift, and enable it when macOS asks:
       ~/.local/bin/wm-switch rift          (back again: wm-switch aerospace)
  2. Raycast -> Settings -> General -> Raycast Hotkey -> press Cmd+Space
  3. Raycast -> Settings -> Extensions -> + -> Add Script Directory ->
       ~/.local/share/omarchy-mac/raycast
       (puts "Omarchy Theme", "Omarchy Background" and the pickers on Cmd+Space)
  4. Zed (optional): open the theme picker and choose "Omarchy" once. After that,
       every theme switch repaints Zed live and your settings.json is never touched.
  5. Log out / back in if Spotlight still owns Cmd+Space

Your previous config was backed up. See the path printed above.

Check the result any time with: ./script/verify.sh
DONE
