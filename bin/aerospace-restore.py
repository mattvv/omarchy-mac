#!/usr/bin/env python3
"""Put windows back on their workspaces when an external monitor returns.

Locking (or any display sleep) drops the DisplayPort link to the ultrawide, so
macOS reports it unplugged and AeroSpace piles its windows onto the laptop.
When the monitor comes back nothing moves them home again.

While the layout is stable this saves window -> workspace as the last known
good layout, whatever monitors are connected (plus which workspace each
monitor set shows). Whenever the monitor set changes, or windows from several
workspaces pile onto one at once (a sub-second blip never shows in
list-monitors), every window that still exists is moved back once things
settle.

    aerospace-restore.py            run the daemon
    aerospace-restore.py restore    restore the saved layout now
"""

from __future__ import annotations

import fcntl
import json
import os
import subprocess
import sys
import time

AS = "/opt/homebrew/bin/aerospace"
MASTER = os.path.expanduser("~/.local/bin/aerospace-master.py")
CACHE_DIR = os.path.expanduser("~/.cache")
LOCK_PATH = os.path.join(CACHE_DIR, "aerospace-restore.lock")
SNAPSHOT_PATH = os.path.join(CACHE_DIR, "aerospace-layout.json")
POLL_SECONDS = 1
# A returning monitor flickers and AeroSpace keeps shuffling for a moment;
# wait this many polls before restoring.
SETTLE_POLLS = 2
COLLAPSE_MIN_WINDOWS = 3
# Only trust a layout as "last known good" once it has sat unchanged this
# long. Otherwise a pile-up that trickles in over a few polls gets saved
# before the collapse check sees it, and restore then puts it right back.
STABLE_POLLS = 10


def aero_json(*args: str):
    proc = subprocess.run([AS, *args, "--json"], capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if proc.returncode != 0:
        return None
    try:
        return json.loads(proc.stdout)
    except json.JSONDecodeError:
        return None


def aero(*args: str) -> None:
    subprocess.run([AS, *args], capture_output=True, stdin=subprocess.DEVNULL)


def monitor_key() -> str | None:
    monitors = aero_json("list-monitors")
    if monitors is None:
        return None
    return "|".join(sorted(m["monitor-name"] for m in monitors))


def current_layout() -> dict | None:
    windows = aero_json("list-windows", "--all", "--format", "%{window-id} %{workspace} %{app-name}")
    visible = aero_json("list-workspaces", "--monitor", "all", "--visible",
                        "--format", "%{workspace} %{monitor-name}")
    focused = aero_json("list-workspaces", "--focused")
    if windows is None or visible is None or not focused:
        return None
    return {
        "windows": {str(w["window-id"]): w["workspace"] for w in windows},
        "apps": {str(w["window-id"]): w["app-name"] for w in windows},
        "visible": {v["monitor-name"]: v["workspace"] for v in visible},
        "focused": focused[0]["workspace"],
    }


LATEST = "_latest"


def load_snapshots() -> dict:
    """{"_latest": last good layout, <monitor key>: that set's visible workspaces}."""
    try:
        with open(SNAPSHOT_PATH) as snapshot_file:
            snapshots = json.load(snapshot_file)
    except (FileNotFoundError, json.JSONDecodeError):
        return {}
    if LATEST not in snapshots:
        # Old format stored a full layout per monitor set; adopt the newest one.
        full = [v for v in snapshots.values() if isinstance(v, dict) and "windows" in v]
        if full:
            snapshots[LATEST] = full[-1]
    return snapshots


def save_snapshot(key: str, layout: dict) -> None:
    snapshots = load_snapshots()
    if snapshots.get(LATEST) == layout and snapshots.get(key) == layout["visible"]:
        return
    print(f"saved layout on {key}: {json.dumps(layout['windows'])}", flush=True)
    snapshots[LATEST] = layout
    snapshots[key] = layout["visible"]
    tmp_path = SNAPSHOT_PATH + ".tmp"
    with open(tmp_path, "w") as snapshot_file:
        json.dump(snapshots, snapshot_file, indent=1)
    os.replace(tmp_path, SNAPSHOT_PATH)


def restore(key: str) -> None:
    snapshots = load_snapshots()
    saved = snapshots.get(LATEST)
    layout = current_layout()
    if not saved or not layout:
        return
    moved = 0
    for window_id, workspace in saved["windows"].items():
        if layout["windows"].get(window_id) not in (None, workspace):
            aero("move-node-to-workspace", "--window-id", window_id, workspace)
            moved += 1
    # Show each monitor's workspace (if this monitor set has been seen), then
    # land on the one that had focus.
    visible = snapshots.get(key)
    if isinstance(visible, dict):
        for workspace in visible.values():
            if workspace != saved["focused"]:
                aero("workspace", workspace)
    aero("workspace", saved["focused"])
    subprocess.run(["/usr/bin/python3", MASTER, "refresh"], capture_output=True, stdin=subprocess.DEVNULL)
    print(f"restored {moved} window(s) on {key}", flush=True)


def collapsed(saved: dict, layout: dict) -> bool:
    """True when windows from several workspaces all landed on one at once.

    A monitor blip shorter than a poll never shows up in list-monitors, so
    the pile-up itself is the signal. Moving windows by hand, one per poll,
    never trips this.
    """
    moved = [
        (workspace, layout["windows"][window_id])
        for window_id, workspace in saved["windows"].items()
        if layout["windows"].get(window_id) not in (None, workspace)
    ]
    sources = {src for src, _ in moved}
    targets = {dst for _, dst in moved}
    return len(moved) >= COLLAPSE_MIN_WINDOWS and len(sources) >= 2 and len(targets) == 1


def run_daemon() -> None:
    os.makedirs(CACHE_DIR, exist_ok=True)
    lock_file = open(LOCK_PATH, "a+")
    try:
        fcntl.flock(lock_file, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit(0)

    last_key = monitor_key()
    # AeroSpace (re)starting with windows piled up is caught by the collapse
    # check below, so startup needs no special case.
    pending = False
    stable_polls = 0
    candidate = None
    candidate_polls = 0
    while True:
        time.sleep(POLL_SECONDS)
        key = monitor_key()
        if key is None:
            continue
        if key != last_key:
            print(f"monitors changed from {last_key} to {key}", flush=True)
            last_key = key
            # Any monitor change can reshuffle windows; always put them back.
            pending = bool(key)
            stable_polls = 0
            candidate = None
            continue
        stable_polls += 1
        # No displays (lid closed): nothing meaningful to read or save.
        if not key:
            continue
        layout = current_layout()
        if not layout or monitor_key() != key:
            continue
        saved = load_snapshots().get(LATEST)
        if not pending and saved and collapsed(saved, layout):
            print("windows collapsed onto one workspace; restoring once settled", flush=True)
            pending = True
            stable_polls = 0
            candidate = None
            continue
        if pending:
            if stable_polls >= SETTLE_POLLS:
                restore(key)
                pending = False
            candidate = None
            continue
        # AeroSpace can report no windows at all while the screen is locked;
        # saving that would wipe the snapshot collapse detection relies on.
        if not layout["windows"]:
            candidate = None
            continue
        if layout != candidate:
            candidate = layout
            candidate_polls = 0
            continue
        candidate_polls += 1
        if candidate_polls >= STABLE_POLLS:
            save_snapshot(key, layout)


LOG_PATH = os.path.join(CACHE_DIR, "aerospace-restore.log")


class TimestampedLog:
    def __init__(self, path: str):
        self.log_file = open(path, "a", buffering=1)

    def write(self, text: str) -> None:
        for line in text.splitlines():
            self.log_file.write(time.strftime("%Y-%m-%d %H:%M:%S ") + line + "\n")

    def flush(self) -> None:
        self.log_file.flush()


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "restore":
        restore(monitor_key() or "")
    else:
        os.makedirs(CACHE_DIR, exist_ok=True)
        sys.stdout = TimestampedLog(LOG_PATH)
        sys.stderr = sys.stdout
        run_daemon()
