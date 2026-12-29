#!/usr/bin/env bash
SAS=/opt/homebrew/bin/SwitchAudioSource
PIN="$HOME/.local/state/omarchy-mac/audio_input_pin"
if [ -s "$PIN" ]; then
  rm -f "$PIN"
else
  "$SAS" -c -t input > "$PIN"
fi
"$HOME/.config/sketchybar/plugins-omarchy/audio_devices.sh"
