#!/usr/bin/env python3
"""Fill in the parts of the window-manager configs that differ between Macs.

    render_config.py detect              write missing keys to machine.env
    render_config.py aerospace TEMPLATE  print ~/.aerospace.toml
    render_config.py rift TEMPLATE       print ~/.config/rift/config.toml

machine.env belongs to the Mac, not the repo: an update never overwrites a value in it.
    EXTERNAL_DISPLAY  name(s) of the monitor workspaces 2-10 live on, comma separated;
                      empty = no pinning
    BUILTIN_UUID      the laptop panel (empty on a desktop Mac)
    BUILTIN_NOTCH     1 if that panel has a notch
Runs under /usr/bin/python3 (3.9).
"""
import ctypes
import os
import re
import subprocess
import sys
from pathlib import Path

ENV = Path(os.environ.get("OMARCHY_MACHINE_ENV", Path.home() / ".config/omarchy-mac/machine.env"))


def load() -> dict:
    if not ENV.exists():
        return {}
    pairs = (l.split("=", 1) for l in ENV.read_text().splitlines() if "=" in l and not l.startswith("#"))
    return {k.strip(): v.strip().strip('"') for k, v in pairs}


def builtin_uuid() -> str:
    cg = ctypes.CDLL("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")
    cs = ctypes.CDLL("/System/Library/Frameworks/ColorSync.framework/ColorSync")
    cf = ctypes.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
    cs.CGDisplayCreateUUIDFromDisplayID.restype = ctypes.c_void_p
    cf.CFUUIDCreateString.restype = ctypes.c_void_p
    cf.CFUUIDCreateString.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
    cf.CFStringGetCString.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_long, ctypes.c_uint32]
    ids, n = (ctypes.c_uint32 * 16)(), ctypes.c_uint32()
    cg.CGGetOnlineDisplayList(16, ids, ctypes.byref(n))
    for display in ids[: n.value]:
        if cg.CGDisplayIsBuiltin(display):
            buf = ctypes.create_string_buffer(64)
            text = cf.CFUUIDCreateString(None, cs.CGDisplayCreateUUIDFromDisplayID(display))
            cf.CFStringGetCString(text, buf, 64, 0x08000100)
            return buf.value.decode()
    return ""


def screens() -> list:
    """[(name, has_notch, width)] for every connected screen."""
    js = ('ObjC.import("AppKit"); const s=$.NSScreen.screens; const r=[];'
          "for (let i=0;i<s.count;i++){const c=s.objectAtIndex(i);"
          'r.push([c.localizedName.js, c.safeAreaInsets.top>0?1:0, c.frame.size.width].join("|"))}; r.join("\\n")')
    out = subprocess.run(["/usr/bin/osascript", "-l", "JavaScript", "-e", js], capture_output=True, text=True).stdout
    return [(n, notch == "1", float(w)) for n, notch, w in (l.rsplit("|", 2) for l in out.splitlines() if l)]


def detect() -> None:
    env, found = load(), screens()
    uuid = env.get("BUILTIN_UUID") or builtin_uuid()
    external = sorted((s for s in found if not re.search(r"built-?in|color lcd", s[0], re.I)), key=lambda s: -s[2])
    env["BUILTIN_UUID"] = uuid
    if uuid and not env.get("BUILTIN_NOTCH"):
        env["BUILTIN_NOTCH"] = "1" if any(s[1] for s in found) else "0"
    if uuid and not env.get("EXTERNAL_DISPLAY") and external:
        env["EXTERNAL_DISPLAY"] = external[0][0]
    env.setdefault("EXTERNAL_DISPLAY", "")
    ENV.parent.mkdir(parents=True, exist_ok=True)
    ENV.write_text("# This Mac's displays, read by render_config.py. Yours to edit; updates keep it.\n"
                   + "".join(f'{k}="{v}"\n' for k, v in sorted(env.items())))


def externals(env: dict) -> list:
    return [n.strip() for n in env.get("EXTERNAL_DISPLAY", "").split(",") if n.strip()]


def fill(text: str, blocks: dict) -> str:
    for name, body in blocks.items():
        marker = f"#@{name}@\n"
        if text.count(marker) != 1:
            sys.exit(f"render_config: expected one {marker.strip()} in the template")
        text = text.replace(marker, body)
    return text.replace("__HOME__", str(Path.home()))


def rift(text: str, env: dict) -> str:
    uuid, ext = env.get("BUILTIN_UUID"), externals(env)
    scrolling = gaps = ""
    if uuid:
        scrolling = f'''# Laptop: nearly full width, leaving about 80pt of the next window showing.
[settings.layout.scrolling.per_display."{uuid}"]
column_width_ratio = 0.95
max_column_width_ratio = 0.95
'''
    if uuid and env.get("BUILTIN_NOTCH") == "1":
        gaps = f'''# Notched display: Rift already starts below the notch, so less room for the bar.
[settings.layout.gaps.per_display."{uuid}".outer]
top = 18
left = 12
bottom = 12
right = 12
'''
    rules = []
    if uuid:
        where = ', display = "builtin"' if ext else ""
        rules.append(f'  {{ workspace = 0{where}, layout = "scrolling" }},')
    if uuid and ext:
        names = ", ".join(f'"{n}"' for n in ext)
        rules += [f"  {{ workspace = {i}, display = [{names}] }}," for i in range(1, 10)]
    body = "# 1 on the laptop, the rest on the external monitor when it is connected.\nworkspace_rules = [\n"
    return fill(text, {"builtin-scrolling": scrolling, "builtin-gaps": gaps,
                       "workspace-rules": body + "".join(r + "\n" for r in rules) + "]\n"})


def aerospace(text: str, env: dict) -> str:
    ext, body = externals(env), ""
    if env.get("BUILTIN_UUID") and ext:
        names = ", ".join("'%s'" % re.sub(r"([.()\[\]*+?^$|\\])", r"\\\1", n) for n in ext)
        body = ("# Docked: 1 on the laptop, the rest on the external. Undocked, an unmatched pattern\n"
                "# falls back to the main monitor, so everything lands on the laptop.\n"
                "[workspace-to-monitor-force-assignment]\n    1  = 'built-in'\n"
                + "".join(f"    {i:<2} = [{names}]\n" for i in range(2, 11)))
    text = text.replace("__BUILTIN_TOP__", "24" if env.get("BUILTIN_NOTCH", "1") == "1" else "62")
    return fill(text, {"workspace-monitors": body})


def main(argv: list) -> int:
    if argv[:1] == ["detect"]:
        detect()
    elif len(argv) == 2 and argv[0] in ("rift", "aerospace"):
        sys.stdout.write({"rift": rift, "aerospace": aerospace}[argv[0]](Path(argv[1]).read_text(), load()))
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
