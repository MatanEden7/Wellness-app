#!/usr/bin/env python3
"""Merged coverage report for WellnessKit: every test bundle, one llvm-cov JSON.

SwiftPM builds each test target as its own bundle, and `swift test
--enable-code-coverage` exports coverage for only one of them (the gate then saw
just TestHygieneTests and passed on nothing). This merges the raw profiles of the run
and exports them against every `*.xctest` bundle, so each module's lines count
wherever any test target reached them. See docs/TESTING.md ("Coverage gate").

    tools/coverage/export.py clean <package dir>        # before the run: drop old profiles
    tools/coverage/export.py export <package dir> <out.json>
"""
import glob
import os
import platform
import shutil
import subprocess
import sys


def tool(name: str) -> list[str]:
    if platform.system() == "Darwin":
        return ["xcrun", name]
    return [shutil.which(name) or name]


def swiftpm_path(package: str, *args: str) -> str:
    out = subprocess.run(["swift", *args], cwd=package, check=True, capture_output=True, text=True)
    return out.stdout.strip().splitlines()[-1]


def codecov_dir(package: str) -> str:
    return os.path.dirname(swiftpm_path(package, "test", "--show-codecov-path"))


def bundles(package: str) -> list[str]:
    """The executable inside every test bundle (macOS: Contents/MacOS/<name>)."""
    bin_path = swiftpm_path(package, "build", "--show-bin-path")
    found = []
    for bundle in sorted(glob.glob(os.path.join(bin_path, "*.xctest"))):
        name = os.path.splitext(os.path.basename(bundle))[0]
        inner = os.path.join(bundle, "Contents", "MacOS", name)
        found.append(inner if os.path.exists(inner) else bundle)
    return found


def clean(package: str) -> int:
    directory = codecov_dir(package)
    for raw in glob.glob(os.path.join(directory, "*.profraw")):
        os.remove(raw)
    return 0


def export(package: str, out: str) -> int:
    directory = codecov_dir(package)
    raws = sorted(glob.glob(os.path.join(directory, "*.profraw")))
    objects = bundles(package)
    if not raws:
        print(f"coverage: no profiles in {directory} — run the tests with --enable-code-coverage first")
        return 1
    if not objects:
        print("coverage: no test bundles found")
        return 1
    merged = os.path.join(directory, "merged.profdata")
    subprocess.run(tool("llvm-profdata") + ["merge", "-sparse", *raws, "-o", merged], check=True)
    args = [objects[0]] + [x for o in objects[1:] for x in ("-object", o)]
    with open(out, "w") as f:
        subprocess.run(tool("llvm-cov") + ["export", "-format=text", "-summary-only",
                                           "-instr-profile", merged, *args], stdout=f, check=True)
    print(f"coverage: {len(raws)} profiles × {len(objects)} test bundles → {out}")
    return 0


def main() -> int:
    if len(sys.argv) < 3 or sys.argv[1] not in ("clean", "export"):
        print(__doc__)
        return 2
    if sys.argv[1] == "clean":
        return clean(sys.argv[2])
    if len(sys.argv) < 4:
        print(__doc__)
        return 2
    return export(sys.argv[2], sys.argv[3])


if __name__ == "__main__":
    sys.exit(main())
