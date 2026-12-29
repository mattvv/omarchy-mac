#!/usr/bin/env bash
for i in volume battery wifi cpu memory clock bluetooth ai display theme unifi lid; do
  sketchybar --set $i popup.drawing=off 2>/dev/null
done
