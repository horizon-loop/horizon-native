#!/usr/bin/env python3
"""Copies HorizonUI's OpenUI Lang contract from the web library (the source of truth) into the OpenUI tests.

    ../horizon-ui/openui/{library.json, UPSTREAM.json, fixtures/, spec-1.0/} -> ios/Tests/HorizonOpenUITests/Fixtures/

library.json is the web library's spec: HorizonOpenUITests checks that HorizonOpenUI exports it, and
tools/openui-swift.py generates the components from this copy. fixtures/ are the A2UI fixtures as OpenUI Lang programs,
whole and streamed, with lang-core's results; spec-1.0/ is OpenUI's own conformance suite; UPSTREAM.json records the
OpenUI commit and lang-core version they come from. Files the web library no longer has are removed.

    python3 tools/sync-openui.py [--web ../horizon-ui] [--check]
"""
import argparse
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FIXTURES = ROOT / "ios/Tests/HorizonOpenUITests/Fixtures"
FILES = ["library.json", "UPSTREAM.json"]
TREES = ["fixtures", "spec-1.0"]


def plan(web: pathlib.Path) -> tuple[dict[pathlib.Path, bytes], list[pathlib.Path]]:
    source = web / "openui"
    writes = {FIXTURES / name: (source / name).read_bytes() for name in FILES}
    for tree in TREES:
        for path in sorted((source / tree).rglob("*")):
            if path.is_file() and path.name != ".DS_Store":
                writes[FIXTURES / path.relative_to(source)] = path.read_bytes()
    stale = [path for path in sorted(FIXTURES.rglob("*")) if path.is_file() and path not in writes]
    return writes, stale


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--web", type=pathlib.Path, default=ROOT.parent / "horizon-ui",
                        help="the web library checkout")
    parser.add_argument("--check", action="store_true", help="fail if the copies are stale")
    args = parser.parse_args()
    writes, stale = plan(args.web)
    changed = [path for path, data in writes.items() if not path.exists() or path.read_bytes() != data]
    if args.check:
        for path in changed + stale:
            print(f"{path.relative_to(ROOT)} is stale: run python3 tools/sync-openui.py", file=sys.stderr)
        return 1 if changed or stale else 0
    for path in changed:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(writes[path])
    for path in stale:
        path.unlink()
    for directory in sorted((p for p in FIXTURES.rglob("*") if p.is_dir()), reverse=True):
        if not any(directory.iterdir()):
            directory.rmdir()
    print(f"{len(writes)} files: {len(changed)} updated, {len(stale)} removed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
