#!/usr/bin/env python3
"""Writes the A2UI icon table: ios/Sources/HorizonGenUIViews/Resources/icons.json.

Two name sets, both drawn as Lucide outlines flattened to SVG path data in the 24x24 viewBox (circles, rects, lines
and polylines become paths):
- `basic`: the A2UI Basic Catalog `Icon` names (`accountCircle`, `add`, ...), each mapped to the closest Lucide icon;
- `horizon`: the HorizonUI icon names that the HorizonUI catalog's `icon` props take (`Check`, `GitBranch`, ...), read
  from the web library's `src/icons/index.ts`.
Swift (HorizonGenUIViews) and Compose (horizon-a2ui) both read the one JSON file. The sources are the web library's icon
module and its `lucide-react` (ISC licence):

    python3 tools/a2ui-icons.py [--web ../horizon-ui] [--check]
"""
import argparse
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "ios/Sources/HorizonGenUIViews/Resources/icons.json"

# A2UI v1.0 Basic Catalog icon name -> Lucide icon.
ICONS = {
    "accountCircle": "circle-user", "add": "plus", "arrowBack": "arrow-left", "arrowForward": "arrow-right",
    "attachFile": "paperclip", "calendarToday": "calendar", "call": "phone", "camera": "camera", "check": "check",
    "close": "x", "delete": "trash-2", "download": "download", "edit": "pencil", "event": "calendar-days",
    "error": "circle-alert", "fastForward": "fast-forward", "favorite": "heart", "favoriteOff": "heart-off",
    "folder": "folder", "help": "circle-question-mark", "home": "house", "info": "info", "locationOn": "map-pin",
    "lock": "lock", "lockOpen": "lock-open", "mail": "mail", "menu": "menu", "moreVert": "ellipsis-vertical",
    "moreHoriz": "ellipsis", "notificationsOff": "bell-off", "notifications": "bell", "pause": "pause",
    "payment": "credit-card", "person": "user", "phone": "smartphone", "photo": "image", "play": "play",
    "print": "printer", "refresh": "refresh-cw", "rewind": "rewind", "search": "search", "send": "send",
    "settings": "settings", "share": "share-2", "shoppingCart": "shopping-cart", "skipNext": "skip-forward",
    "skipPrevious": "skip-back", "star": "star", "starHalf": "star-half", "starOff": "star-off", "stop": "square",
    "upload": "upload", "visibility": "eye", "visibilityOff": "eye-off", "volumeDown": "volume-1",
    "volumeMute": "volume", "volumeOff": "volume-x", "volumeUp": "volume-2", "warning": "triangle-alert",
}

# Elements are one-line (`["path", { d: "..." }]`) or spread over lines when the path data is long.
ELEMENT = re.compile(r'\[\s*"(\w+)",\s*\{([^}]*)\}\s*\]')
ATTR = re.compile(r'(\w+):\s*"([^"]*)"')


def fmt(v: float) -> str:
    return f"{v:g}"


def to_path(kind: str, a: dict) -> str:
    geometry = ("cx", "cy", "r", "rx", "ry", "x", "y", "x1", "y1", "x2", "y2", "width", "height")
    f = {k: float(v) for k, v in a.items() if k in geometry}
    if kind == "path":
        return a["d"]
    if kind == "circle":
        cx, cy, r = f["cx"], f["cy"], f["r"]
        return f"M{fmt(cx - r)} {fmt(cy)}a{fmt(r)} {fmt(r)} 0 1 0 {fmt(2 * r)} 0a{fmt(r)} {fmt(r)} 0 1 0 {fmt(-2 * r)} 0"
    if kind == "ellipse":
        cx, cy, rx, ry = f["cx"], f["cy"], f["rx"], f["ry"]
        return (f"M{fmt(cx - rx)} {fmt(cy)}a{fmt(rx)} {fmt(ry)} 0 1 0 {fmt(2 * rx)} 0"
                f"a{fmt(rx)} {fmt(ry)} 0 1 0 {fmt(-2 * rx)} 0")
    if kind == "line":
        return f"M{fmt(f['x1'])} {fmt(f['y1'])}L{fmt(f['x2'])} {fmt(f['y2'])}"
    if kind in ("polyline", "polygon"):
        nums = [float(n) for n in re.split(r"[\s,]+", a["points"].strip())]
        pts = [f"{fmt(nums[i])} {fmt(nums[i + 1])}" for i in range(0, len(nums), 2)]
        return "M" + "L".join(pts) + ("Z" if kind == "polygon" else "")
    if kind == "rect":
        x, y, w, h = f.get("x", 0.0), f.get("y", 0.0), f["width"], f["height"]
        r = min(f.get("rx", f.get("ry", 0.0)), w / 2, h / 2)
        if r == 0:
            return f"M{fmt(x)} {fmt(y)}h{fmt(w)}v{fmt(h)}h{fmt(-w)}Z"
        return (f"M{fmt(x + r)} {fmt(y)}h{fmt(w - 2 * r)}a{fmt(r)} {fmt(r)} 0 0 1 {fmt(r)} {fmt(r)}"
                f"v{fmt(h - 2 * r)}a{fmt(r)} {fmt(r)} 0 0 1 {fmt(-r)} {fmt(r)}h{fmt(-(w - 2 * r))}"
                f"a{fmt(r)} {fmt(r)} 0 0 1 {fmt(-r)} {fmt(-r)}v{fmt(-(h - 2 * r))}"
                f"a{fmt(r)} {fmt(r)} 0 0 1 {fmt(r)} {fmt(-r)}Z")
    raise ValueError(f"unsupported SVG element {kind}")


def lucide_paths(lucide: pathlib.Path, file_name: str) -> list[str]:
    source = (lucide / "dist/esm/icons" / f"{file_name}.mjs").read_text()
    # Renamed icons re-export their new name: `export { default } from './trash.mjs';`.
    while (alias := re.search(r"export \{ default \} from '\./([\w-]+)\.mjs'", source)) and "node:" not in source:
        source = (lucide / "dist/esm/icons" / f"{alias.group(1)}.mjs").read_text()
    node = source[source.index("node:"):source.index("aliases") if "aliases" in source else None]
    return [to_path(kind, dict(ATTR.findall(attrs))) for kind, attrs in ELEMENT.findall(node)]


def horizon_icons(web: pathlib.Path, lucide: pathlib.Path) -> dict[str, list[str]]:
    """HorizonUI name -> Lucide paths, from `export const Name = wrapIcon("Name", LAlias)` and its import."""
    index = (web / "src/icons/index.ts").read_text()
    aliases = dict((alias, export) for export, alias in re.findall(r"(\w+) as (L\w+)", index))
    files = {}
    for names, file_name in re.findall(r"export \{([^}]*)\} from '\./icons/([\w-]+)\.mjs'",
                                       (lucide / "dist/esm/lucide-react.mjs").read_text()):
        files.update((name, file_name) for name in re.findall(r"default as (\w+)", names))
    icons = {}
    for name, alias in re.findall(r'export const \w+ = wrapIcon\("(\w+)", (L\w+)\)', index):
        icons[name] = lucide_paths(lucide, files[aliases[alias]])
    return icons


def build(web: pathlib.Path) -> str:
    lucide = web / "node_modules/lucide-react"
    basic = {name: lucide_paths(lucide, lucide_name) for name, lucide_name in ICONS.items()}
    body = {"source": "Lucide (ISC), via lucide-react", "viewBox": 24, "basic": basic,
            "horizon": horizon_icons(web, lucide)}
    return json.dumps(body, indent=1, sort_keys=False) + "\n"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--web", type=pathlib.Path, default=ROOT.parent / "horizon-ui",
                        help="the web library checkout (src/icons, node_modules/lucide-react)")
    parser.add_argument("--check", action="store_true", help="fail if icons.json is stale")
    args = parser.parse_args()
    text = build(args.web)
    if args.check:
        if OUT.read_text() != text:
            print(f"{OUT.relative_to(ROOT)} is stale: run python3 tools/a2ui-icons.py", file=sys.stderr)
            return 1
        return 0
    OUT.write_text(text)
    body = json.loads(text)
    print(f"wrote {OUT.relative_to(ROOT)} ({len(body['basic'])} basic, {len(body['horizon'])} HorizonUI icons)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
