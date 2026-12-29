#!/usr/bin/python3
"""Rift state for the bar.  workspaces -> "<focused> <used...>"   layout -> mode"""
import json, subprocess, sys

def main():
    out = subprocess.run(["/opt/homebrew/bin/rift-cli", "query", "workspaces"],
                         capture_output=True, text=True, timeout=3).stdout
    ws = json.loads(out)
    # Two displays each have an active workspace; only one is focused.
    cur = next((w for w in ws if w["is_focused"]), None) or next(w for w in ws if w["is_active"])
    if sys.argv[1] == "layout":
        print(cur["layout_mode"])
    else:
        print(cur["index"] + 1, *[w["index"] + 1 for w in ws if w["window_count"]])

try:
    main()
except (StopIteration, ValueError, subprocess.TimeoutExpired):
    sys.exit(1)
