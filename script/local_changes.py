#!/usr/bin/env python3
"""Which installed files were edited by hand on this Mac?

An installed file that matches ANY version this repo ever shipped is just old, and safe to
replace. One that matches none was customised, and an install would overwrite it.

    local_changes.py           list customised files
    local_changes.py is PATH   exit 0 if the installed copy of repo file PATH is customised
"""
import subprocess
import sys
from pathlib import Path

REPO, HOME = Path(__file__).resolve().parent.parent, Path.home()
sys.dont_write_bytecode = True
sys.path.insert(0, str(REPO / "bin"))
import render_config  # noqa: E402
FIXED = {
    "config/aerospace.toml": HOME / ".aerospace.toml",
    "config/rift/config.toml": HOME / ".config/rift/config.toml",
    "config/wezterm.lua": HOME / ".wezterm.lua",
    "config/ghostty/config": HOME / ".config/ghostty/config",
    "config/starship.toml": HOME / ".config/starship.toml",
    "config/sketchybar/sketchybarrc": HOME / ".config/sketchybar/sketchybarrc",
    "config/menu.jsonc": HOME / ".local/share/omarchy-mac/menu.jsonc",
}


def git(*args, stdin=None) -> str:
    return subprocess.run(["git", "-C", str(REPO), *args], input=stdin, capture_output=True, text=True).stdout


def shipped(path: str) -> set:
    revs = git("log", "--all", "--format=%H", "--", path).split()
    versions = {git("show", f"{r}:{path}") for r in revs}
    here = REPO / path
    if here.exists():
        versions.add(here.read_text())
    render = {"config/aerospace.toml": render_config.aerospace, "config/rift/config.toml": render_config.rift}.get(path)
    if render:   # templates: what got installed is the rendered text
        env = render_config.load()
        for text in list(versions):
            try:
                versions.add(render(text, env))
            except SystemExit:   # predates the markers, so it was installed as is
                pass
    # bin/ is copied as is and may mention the placeholder; configs have it filled in.
    return {t.strip() for v in versions for t in (v, v.replace("__HOME__", str(HOME)))}


def installed() -> dict:
    files = dict(FIXED)
    for f in (REPO / "config/sketchybar/plugins").iterdir():
        files[str(f.relative_to(REPO))] = HOME / ".config/sketchybar/plugins-omarchy" / f.name
    for f in (REPO / "bin").iterdir():
        if f.suffix in (".sh", ".py") or f.name == "wm-switch":
            files[str(f.relative_to(REPO))] = HOME / ".local/bin" / f.name
    return files


def customised(path: str, live: Path) -> bool:
    return live.is_file() and live.read_text().strip() not in shipped(path)


if __name__ == "__main__":
    files = installed()
    if sys.argv[1:2] == ["is"]:
        sys.exit(0 if customised(sys.argv[2], files[sys.argv[2]]) else 1)
    for path, live in sorted(files.items()):
        if customised(path, live):
            print(f"{path}\t{live}")
    # Files nobody here shipped: add-ons to keep in mind, not to delete.
    names = {live.name for live in files.values()}
    plugins = HOME / ".config/sketchybar/plugins-omarchy"
    for f in sorted(plugins.iterdir()) if plugins.is_dir() else []:
        if f.is_file() and f.name not in names:
            print(f"(not in repo)\t{f}")
