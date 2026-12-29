#!/usr/bin/env bash
# Fills the volume popup's output/input rows and pin label.
source "$HOME/.config/sketchybar/theme.sh" 2>/dev/null
FG=${FG:-0xffcacccc}
ACCENT=${ACCENT:-0xff798186}
MUTED=${MUTED:-0xff4b4e55}
SAS=/opt/homebrew/bin/SwitchAudioSource
STATE="$HOME/.local/state/omarchy-mac"
mkdir -p "$STATE"

for kind in output input; do
  current=$("$SAS" -c -t $kind 2>/dev/null)
  # Remembered so audio_select.sh can map a row back to its device name.
  "$SAS" -a -t $kind 2>/dev/null > "$STATE/audio_$kind"
  for slot in 1 2 3 4 5 6; do
    device=$(sed -n "${slot}p" "$STATE/audio_$kind")
    if [ -z "$device" ]; then
      sketchybar --set volume.$kind.$slot drawing=off
    elif [ "$device" = "$current" ]; then
      sketchybar --set volume.$kind.$slot drawing=on label="● $device" label.color=$ACCENT
    else
      sketchybar --set volume.$kind.$slot drawing=on label="○ $device" label.color=$FG
    fi
  done
done

PINNED=$(cat "$STATE/audio_input_pin" 2>/dev/null)
if [ -n "$PINNED" ]; then
  sketchybar --set volume.pin label="Pin input: on ($PINNED)" label.color=$ACCENT
else
  sketchybar --set volume.pin label="Pin input: off" label.color=$MUTED
fi
