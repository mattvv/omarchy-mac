#!/usr/bin/env bash
# Left click toggles UniFi Endpoint's own panel under the icon; right click shows the
# status popup.
#
# The panel is an AXPopover on the app's status item. With the menu bar auto-hidden it
# opens at the screen's top left, so it is moved after opening. Moving and closing need
# Accessibility for sketchybar; without it the panel still opens, just in the corner.
# AXCancel, Escape and pressing the status item do not close it. Hiding the app does.
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
DIR="$HOME/.config/sketchybar/plugins-omarchy"

if [ "$BUTTON" = right ]; then exec "$DIR/unifi_popup.sh"; fi
"$DIR/popup_close.sh"

# The app dismisses its panel on any outside mouse-down, this click included, so by now
# it always looks closed. unifi.sh records on hover whether it was open; if it was, the
# click has already closed it and reopening would make the toggle impossible.
STATE="${TMPDIR:-/tmp}/omarchy-unifi-panel-open"
if [ -e "$STATE" ]; then
  rm -f "$STATE"
  exec osascript -e 'tell application "System Events" to set visible of (first process whose bundle identifier is "com.ui.uid.standard-desktop") to false'
fi
touch "$STATE"

exec osascript -l JavaScript - <<'JS'
ObjC.import('AppKit')
const BAR = 38, GAP = 4
const flip = $.NSScreen.screens.objectAtIndex(0).frame.size.height
const m = $.NSEvent.mouseLocation          // before opening, while still on the icon
const app = Application.currentApplication(); app.includeStandardAdditions = true
const se = Application('System Events')

function popover() {
  try {
    const p = se.processes.whose({ bundleIdentifier: 'com.ui.uid.standard-desktop' })[0]
    const pops = p.menuBars[1].menuBarItems[0].popOvers
    return pops.length ? pops[0] : null
  } catch (e) { return null }
}

function place(pop) {
  const [w, h] = pop.size()
  let f = $.NSScreen.mainScreen.frame
  for (let i = 0; i < $.NSScreen.screens.count; i++) {
    const s = $.NSScreen.screens.objectAtIndex(i).frame
    if (m.x >= s.origin.x && m.x < s.origin.x + s.size.width &&
        m.y >= s.origin.y && m.y <= s.origin.y + s.size.height) f = s
  }
  const top = flip - f.origin.y - f.size.height
  const x = Math.max(f.origin.x + GAP, Math.min(m.x - w / 2, f.origin.x + f.size.width - w - GAP))
  const barOnTop = m.y > f.origin.y + f.size.height / 2
  const y = barOnTop ? top + BAR + GAP : top + f.size.height - BAR - GAP - h
  pop.position = [Math.round(x), Math.round(y)]
}

app.doShellScript("/usr/bin/open -a 'UniFi Endpoint'")
for (let i = 0; i < 100; i++) {            // up to ~5s, in case the app has to launch
  const pop = popover()
  if (pop) { place(pop); break }
  delay(0.03)
}
JS
