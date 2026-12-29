#!/usr/bin/env bash
# $NAME is volume.<output|input>.<slot>
SAS=/opt/homebrew/bin/SwitchAudioSource
STATE="$HOME/.local/state/omarchy-mac"
kind=$(echo "$NAME" | cut -d. -f2)
slot=$(echo "$NAME" | cut -d. -f3)
device=$(sed -n "${slot}p" "$STATE/audio_$kind" 2>/dev/null)
[ -z "$device" ] && exit 0

"$SAS" -t $kind -s "$device" >/dev/null
# Choosing an input while pinned moves the pin, so the enforcer doesn't undo it.
if [ $kind = input ] && [ -s "$STATE/audio_input_pin" ]; then
  printf '%s\n' "$device" > "$STATE/audio_input_pin"
fi
"$HOME/.config/sketchybar/plugins-omarchy/audio_devices.sh"
NAME=volume "$HOME/.config/sketchybar/plugins-omarchy/volume.sh"
