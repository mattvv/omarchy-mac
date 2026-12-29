#!/usr/bin/env bash

# Close this item's popup when the pointer leaves the bar.
if [ "$SENDER" = "mouse.exited.global" ] || [ "$SENDER" = "mouse.exited" ]; then
  sketchybar --set "$NAME" popup.drawing=off
  exit 0
fi
# Omarchy shell.json clock format, 12-hour: "dddd h:mm A"
sketchybar --set "$NAME" label="$(date '+%A %-I:%M %p')"
