#!/usr/bin/env python3
"""Coverage gate for WellnessKit.

Reads the llvm-cov JSON that `swift test --enable-code-coverage` writes, prints
line coverage per module, and exits 1 when a module is below its floor in
floors.json. See docs/TESTING.md ("Coverage gate").

    tools/coverage/check.py <codecov.json>            # gate
    tools/coverage/check.py <codecov.json> --files    # also list every file under 85%
    tools/coverage/check.py <codecov.json> --exclude-device-only
        # PROPOSAL, unused until the user decides: leave out device_only.json's files
"""
import json
import pathlib
import sys
from collections import defaultdict

FLOORS = pathlib.Path(__file__).with_name("floors.json")
DEVICE_ONLY = pathlib.Path(__file__).with_name("device_only.json")


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 2
    report = json.load(open(sys.argv[1]))
    floors = json.load(open(FLOORS))
    show_files = "--files" in sys.argv[2:]
    excluded = set()
    if "--exclude-device-only" in sys.argv[2:]:
        excluded = set(json.load(open(DEVICE_ONLY))["files"])
        print(f"leaving out {len(excluded)} device-only files ({DEVICE_ONLY.name})")

    modules = defaultdict(lambda: [0, 0])
    files = []
    for f in report["data"][0]["files"]:
        path = f["filename"]
        if "/Sources/" not in path:
            continue
        rel = path.split("/Sources/", 1)[1]
        if rel in excluded:
            continue
        lines = f["summary"]["lines"]
        module = rel.split("/", 1)[0]
        modules[module][0] += lines["covered"]
        modules[module][1] += lines["count"]
        files.append((rel, lines["covered"], lines["count"]))

    if not modules:
        print("coverage gate: no Sources/ files in the report — wrong file?")
        return 1

    failed = []
    print(f"{'module':24} {'lines':>7} {'floor':>7}")
    for module in sorted(modules):
        covered, count = modules[module]
        pct = 100.0 * covered / max(count, 1)
        floor = floors.get(module)
        mark = ""
        if floor is None:
            mark = "  (no floor set)"
            failed.append(f"{module}: no floor in {FLOORS.name}")
        elif pct < floor:
            mark = "  BELOW FLOOR"
            failed.append(f"{module}: {pct:.1f}% < {floor}%")
        print(f"{module:24} {pct:6.1f}% {floor if floor is not None else '-':>6}%{mark}")

    for module in sorted(set(floors) - set(modules)):
        failed.append(f"{module}: has a floor but is missing from the report")

    if show_files:
        print("\nfiles under 85% (more than 5 lines):")
        for rel, covered, count in sorted(files, key=lambda r: r[1] / max(r[2], 1)):
            pct = 100.0 * covered / max(count, 1)
            if pct < 85 and count > 5:
                print(f"  {pct:5.1f}%  {covered:5d}/{count:5d}  {rel}")

    if failed:
        print("\ncoverage gate FAILED:")
        for line in failed:
            print(f"  {line}")
        return 1
    print("\ncoverage gate passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
