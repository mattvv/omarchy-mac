#!/usr/bin/env bash
SAS=/opt/homebrew/bin/SwitchAudioSource
PINNED=$(cat "$HOME/.local/state/omarchy-mac/audio_input_pin" 2>/dev/null)
[ -z "$PINNED" ] && exit 0
[ "$("$SAS" -c -t input)" = "$PINNED" ] && exit 0
# Only switch when the pinned mic is plugged in.
"$SAS" -a -t input | grep -Fxq "$PINNED" || exit 0
"$SAS" -t input -s "$PINNED" >/dev/null
