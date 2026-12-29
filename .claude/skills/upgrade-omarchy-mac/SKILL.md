---
name: upgrade-omarchy-mac
description: Upgrade a Mac that already runs an older omarchy-mac to the current version without losing the user's own settings. Use for "upgrade my mac", "update omarchy-mac", "bring this Mac up to date", or "make this Mac match my other one".
---

# Upgrade an existing omarchy-mac install

`install.sh` is also the upgrader: idempotent, backs up what it replaces, keeps the current
theme and customised terminal/prompt configs. Your job is what a script cannot do: spot the
user's edits, ask for permissions, and prove it worked. Work through the steps in order.

## 1. Look before touching anything

```sh
cat ~/.local/share/omarchy-mac/repo        # the checkout this Mac installed from
sw_vers -productVersion; df -h /System/Volumes/Data | tail -1
git status --short; git branch --show-current; git log --oneline -1
aerospace --version </dev/null; cat ~/.local/state/omarchy-mac/wm 2>/dev/null
```

- Uncommitted or unpushed work in the checkout: stop and ask. Never stash or reset it.
- Under 5 GB free: stop and say so.
- Then `git switch main && git pull --ff-only`. If this file only appeared after the pull,
  re-read it.

## 2. Find the user's own edits

```sh
python3 script/local_changes.py
```

It lists installed files matching no version this repo ever shipped. For each one, diff it
against `git log` history of that file and decide:

- **Monitor names, gaps per display:** goes in `~/.config/omarchy-mac/machine.env` (step 3).
- **Terminal, prompt (`ghostty`, `wezterm`, `starship`):** nothing to do; the installer keeps
  them and writes the new version beside them as `*.omarchy-new`.
- **Bar items, keybindings, scripts:** tell the user what would be lost, in plain words, and
  ask whether to carry it over. Re-apply those after step 4.
- **`(not in repo)`:** add-ons. The installer does not remove them.

An empty list means nothing to preserve. Don't ask questions about it.

## 3. Set this Mac's displays

```sh
python3 bin/render_config.py detect && cat ~/.config/omarchy-mac/machine.env
```

It fills in what is connected now. If `EXTERNAL_DISPLAY` is empty and this is a laptop, ask
whether they use an external monitor for workspaces 2-10, and its name. Do not copy values
from another Mac.

## 4. Install

Warn first: the bar and windows will jump around for a few seconds. Then:

```sh
./install.sh
brew upgrade sketchybar rift riftborders; brew upgrade --cask aerospace
```

- `aerospace --version` containing `SNAPSHOT` is the old scrolling fork. Rift replaces it:
  run `bin/revert-aerospace-fork.sh` instead of the cask upgrade.
- AeroSpace must be 0.22.2 or newer **before** macOS 27.3. Don't install a macOS update as
  part of this.

## 5. Hand over to Rift (needs the user)

Ask: "macOS will ask for Accessibility for Rift; please switch it on." On macOS 27.3+ it is
under *System & App Protection Override*, a much broader permission: say so and let them
choose. Staying on AeroSpace is fine.

```sh
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
WM_WAIT=240 ~/.local/bin/wm-switch rift      # run in the background; returns to AeroSpace on timeout
```

## 6. Prove it

```sh
./script/verify.sh
```

Fix every FAIL. Then take a screenshot (`screencapture -x`) and look at it: the bar should
show the lid and, if UniFi Endpoint is installed, the shield. Compare the window list before
and after; nothing should be missing.

## 7. Tell the user

- Quit (⌘Q) and reopen apps to get square corners. Quitting the terminal ends this session;
  `claude --continue` resumes it.
- `~/.local/bin/wm-switch aerospace` goes back.
- Lid button: red = stays awake when closed. It applies on power only.
- Where the backup is (`~/.config/omarchy-mac-backup-*`), and anything kept or dropped.

Do not commit or push from the machine being upgraded unless asked.
