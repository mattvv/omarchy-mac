#!/usr/bin/env python3
"""Hyprland-style centered master layout for AeroSpace, per workspace.

    1 window : full width
    2 windows: [ master 2/3 | slave 1/3 ]
    3+       : [ left stack 1/4 | master 1/2 | right stack 1/4 ]

Workspaces listed in MODES_PATH are managed; layout_toggle.sh adds/removes
them. New windows become slaves, alternating right then left; closing the
master promotes the oldest slave.

    aerospace-master.py            run the daemon
    aerospace-master.py promote    swap the focused window with the master
    aerospace-master.py refresh    re-read MODES_PATH and lay out newly managed workspaces

AeroSpace has no window-closed event and its trigger-binding does not emit
binding-triggered, so the client commands signal the daemon, and every event
triggers a cheap reconcile that rebuilds only when a tiled window set changed.
"""

from __future__ import annotations

import fcntl
import json
import os
import signal
import subprocess
import sys
import time

AS = "/opt/homebrew/bin/aerospace"
OUTER_GAP_PX = 12
INNER_GAP_PX = 12
CACHE_DIR = os.path.expanduser("~/.cache")
LOCK_PATH = os.path.join(CACHE_DIR, "aerospace-master.lock")
MODES_PATH = os.path.join(CACHE_DIR, "aerospace-master-workspaces")
# Fixed-aspect windows that cannot fill the master column.
SIDE_ONLY_BUNDLE_IDS = {"com.apple.iphonesimulator"}

# workspace -> [master, slave1, slave2, ...] in arrival order
orders: dict[str, list[str]] = {}
screen_width_cache: dict[str, float] = {}
side_only_window_ids: set[str] = set()


def aero(*args: str) -> tuple[int, str]:
    proc = subprocess.run([AS, *args], capture_output=True, text=True, stdin=subprocess.DEVNULL)
    if os.environ.get("AEROSPACE_MASTER_DEBUG") and args[0] not in ("list-windows", "list-workspaces"):
        print(proc.returncode, *args, proc.stderr.strip(), flush=True)
    return proc.returncode, proc.stdout.strip()


def master_workspaces() -> set[str]:
    try:
        with open(MODES_PATH) as modes_file:
            return {line.strip() for line in modes_file if line.strip()}
    except FileNotFoundError:
        return set()


def workspace_monitors() -> dict[str, str]:
    _, out = aero("list-workspaces", "--all", "--format", "%{workspace}|%{monitor-name}")
    return dict(line.split("|", 1) for line in out.splitlines() if "|" in line)


def tiled_window_ids(workspace: str) -> list[str]:
    _, out = aero(
        "list-windows", "--workspace", workspace, "--format", "%{window-id}|%{window-layout}|%{app-bundle-id}"
    )
    window_ids = []
    for line in out.splitlines():
        window_id, layout, bundle_id = line.split("|", 2)
        if layout == "floating":
            continue
        window_ids.append(window_id)
        if bundle_id in SIDE_ONLY_BUNDLE_IDS:
            side_only_window_ids.add(window_id)
    return window_ids


def screen_width_px(monitor_name: str) -> float:
    if monitor_name not in screen_width_cache:
        script = (
            'ObjC.import("AppKit"); var s=$.NSScreen.screens; var r=[];'
            "for (var i=0;i<s.count;i++){var sc=s.objectAtIndex(i);"
            'r.push(sc.localizedName.js+"|"+sc.frame.size.width)}; r.join("\\n")'
        )
        out = subprocess.run(["osascript", "-l", "JavaScript", "-e", script], capture_output=True, text=True).stdout
        for line in out.splitlines():
            name, width = line.rsplit("|", 1)
            screen_width_cache[name] = float(width)
    return screen_width_cache.get(monitor_name, 0.0)


def move_to_far_right(window_id: str) -> None:
    for _ in range(32):
        code, _ = aero("move", "--window-id", window_id, "--boundaries-action", "fail", "right")
        if code != 0:
            return


def build_stack(stack: list[str]) -> None:
    if len(stack) < 2:
        return
    aero("join-with", "--window-id", stack[0], "right")
    for window_id in stack[2:]:
        aero("move", "--window-id", window_id, "left")


def relayout(workspace: str, order: list[str], monitor_name: str) -> None:
    if not order:
        return
    aero("flatten-workspace-tree", "--workspace", workspace)
    aero("layout", "--window-id", order[0], "h_tiles")
    if len(order) < 2:
        return
    master, slaves = order[0], order[1:]
    right_stack, left_stack = slaves[0::2], slaves[1::2]

    for window_id in left_stack + [master] + right_stack:
        move_to_far_right(window_id)
    build_stack(left_stack)
    build_stack(right_stack)
    aero("balance-sizes", "--workspace", workspace)

    column_count = 3 if left_stack else 2
    usable_px = screen_width_px(monitor_name) - 2 * OUTER_GAP_PX - (column_count - 1) * INNER_GAP_PX
    if usable_px <= 0:
        return
    master_fraction = 0.5 if left_stack else 2 / 3
    aero("resize", "--window-id", master, "width", str(int(usable_px * master_fraction)))


def focused_window() -> tuple[str, str] | None:
    _, out = aero("list-windows", "--focused", "--format", "%{window-id}|%{workspace}")
    if "|" not in out:
        return None
    window_id, workspace = out.split("|", 1)
    return window_id, workspace


def reconcile(force_workspace: str | None = None) -> None:
    managed = master_workspaces()
    for workspace in list(orders):
        if workspace not in managed:
            del orders[workspace]
    monitors = workspace_monitors()
    for workspace in managed:
        if workspace not in monitors:
            continue
        current = tiled_window_ids(workspace)
        is_new = workspace not in orders
        previous = orders.get(workspace, [])
        kept = [window_id for window_id in previous if window_id in current]
        added = [window_id for window_id in current if window_id not in kept]
        new_order = kept + added
        if is_new:
            # Entering master mode: the focused window becomes the master.
            focused = focused_window()
            if focused and focused[1] == workspace and focused[0] in new_order:
                new_order.remove(focused[0])
                new_order.insert(0, focused[0])
        if new_order and new_order[0] in side_only_window_ids:
            replacement = next((w for w in new_order if w not in side_only_window_ids), None)
            if replacement:
                new_order.remove(replacement)
                new_order.insert(0, replacement)
        orders[workspace] = new_order
        if is_new or set(new_order) != set(previous) or workspace == force_workspace:
            relayout(workspace, new_order, monitors[workspace])


def promote_focused() -> None:
    focused = focused_window()
    if not focused:
        return
    window_id, workspace = focused
    order = orders.get(workspace, [])
    if window_id not in order or order[0] == window_id or window_id in side_only_window_ids:
        return
    index = order.index(window_id)
    order[0], order[index] = order[index], order[0]
    reconcile(force_workspace=workspace)


def signal_daemon(signal_number: int) -> None:
    try:
        with open(LOCK_PATH) as lock_file:
            os.kill(int(lock_file.read().strip()), signal_number)
    except (FileNotFoundError, ValueError, ProcessLookupError):
        pass


def run_daemon() -> None:
    os.makedirs(CACHE_DIR, exist_ok=True)
    lock_file = open(LOCK_PATH, "a+")
    try:
        fcntl.flock(lock_file, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit(0)
    lock_file.truncate(0)
    lock_file.write(str(os.getpid()))
    lock_file.flush()

    signal.signal(signal.SIGUSR1, lambda *_: promote_focused())
    signal.signal(signal.SIGUSR2, lambda *_: reconcile())

    while True:
        reconcile()
        proc = subprocess.Popen(
            [AS, "subscribe", "--no-send-initial", "window-detected", "focus-changed", "focused-workspace-changed"],
            stdout=subprocess.PIPE,
            text=True,
            bufsize=1,
        )
        for line in proc.stdout:
            try:
                json.loads(line)
            except json.JSONDecodeError:
                continue
            reconcile()
        # AeroSpace restarted or the socket dropped; reconnect.
        time.sleep(2)


if __name__ == "__main__":
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    if command == "promote":
        signal_daemon(signal.SIGUSR1)
    elif command == "refresh":
        signal_daemon(signal.SIGUSR2)
    else:
        run_daemon()
