#!/usr/bin/env python3
"""Capture real Puzzle Tales screenshots on all supported display families."""
import argparse
import datetime
import json
import os
from pathlib import Path
import subprocess
import sys

from screenshot_matrix import DEVICES, LANGUAGE_TESTS, SCENES, pick_simulator

ROOT = Path(__file__).resolve().parents[2]
TOOLS = Path(__file__).resolve().parent
STANDARD = ("iphone", "iphone-large", "ipad")
SUITE = "PuzzleTalesUITests/ScreenshotTests"

def run(args, **kwargs):
    return subprocess.run(args, cwd=ROOT, check=True, **kwargs)

def run_device(target, sim, language, stamp, duo_ready):
    spec = DEVICES[target]
    uid = sim["udid"]
    suffix = language if language != "all" else "all"
    print(f"\n=== {target}: {sim['name']} iOS {sim['runtime']} ({uid}) ===", flush=True)
    # boot may report an already-booted simulator; verify bootstatus separately.
    subprocess.run(["xcrun", "simctl", "boot", uid], cwd=ROOT,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    run(["xcrun", "simctl", "bootstatus", uid, "-b"])
    subprocess.run(["open", "-a", "Simulator"], cwd=ROOT, check=False)

    if target.startswith("duo"):
        pose = "folded, outer display, portrait" if target == "duo-outer" else "fully unfolded, inner display, landscape"
        print(f"Device Hub: set iPhone Duo {pose}. Required PNG: {spec['sizes'][0]}.", flush=True)
        if not duo_ready:
            if not sys.stdin.isatty():
                raise RuntimeError("Duo needs an interactive Device Hub pose change. "
                                   "Set the pose and run just this target with --duo-ready.")
            input("Press Enter ONLY when Device Hub shows the requested display: ")

    # iPad/Wi-Fi-only simulators may not accept cellular flags.
    status = ["xcrun", "simctl", "status_bar", uid, "override", "--time", "9:41",
              "--batteryState", "charged", "--batteryLevel", "100", "--wifiBars", "3"]
    result = subprocess.run(status + ["--cellularMode", "active", "--cellularBars", "4"], cwd=ROOT)
    if result.returncode:
        result = subprocess.run(status, cwd=ROOT)
        if result.returncode:
            print("WARNING: could not set status bar; check the simulator.", file=sys.stderr)

    bundle = ROOT / "build" / "screenshots" / f"{stamp}-{target}-{suffix}.xcresult"
    bundle.parent.mkdir(parents=True, exist_ok=True)
    selector = SUITE if language == "all" else f"{SUITE}/{LANGUAGE_TESTS[language]}"
    env = dict(os.environ, TEST_RUNNER_SCREENSHOT_ORIENTATION=spec["orientation"],
               TEST_RUNNER_SCREENSHOT_ALLOWED_SIZES=",".join(spec["sizes"]))
    run(["xcodebuild", "test", "-project", "PuzzleTales.xcodeproj",
         "-scheme", "PuzzleTales", "-configuration", "Debug",
         "-destination", f"platform=iOS Simulator,id={uid}",
         f"-only-testing:{selector}", "-parallel-testing-enabled", "NO",
         "-resultBundlePath", str(bundle)], env=env)
    run([sys.executable, str(TOOLS / "extract-screenshots.py"), str(bundle),
         "--device", target, "--language", language])

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", nargs="?", default="all", choices=["all", "standard", *DEVICES])
    parser.add_argument("language", nargs="?", default="all", choices=["all", *LANGUAGE_TESTS])
    parser.add_argument("--plan", action="store_true", help="print matrix without starting simulators")
    parser.add_argument("--duo-ready", action="store_true", help="for one Duo target only, after manually setting its pose")
    args = parser.parse_args()
    targets = tuple(DEVICES) if args.target == "all" else STANDARD if args.target == "standard" else (args.target,)
    if args.duo_ready and (len(targets) != 1 or not targets[0].startswith("duo")):
        parser.error("--duo-ready requires one Duo target")
    count = len(SCENES) * (len(LANGUAGE_TESTS) if args.language == "all" else 1)
    for target in targets:
        spec = DEVICES[target]
        print(f"{target}: {count} PNGs; {spec['orientation']}; {', '.join(spec['sizes'])}")
    print(f"Total: {count * len(targets)} screenshots", flush=True)
    if args.plan:
        return 0
    try:
        devices = json.loads(run(["xcrun", "simctl", "list", "devices", "available", "-j"],
                                 capture_output=True, text=True).stdout)
        # Resolve ALL targets before spending time running any tests.
        sims = {target: pick_simulator(devices, target, os.getenv(DEVICES[target]["override"], ""))
                for target in targets}
        if any(t.startswith("duo") for t in targets) and not args.duo_ready and not sys.stdin.isatty():
            raise RuntimeError("Duo requires Device Hub interaction. Use an interactive terminal, "
                               "or run standard and each prepared Duo display separately.")
        stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S-%f")
        for target in targets:
            run_device(target, sims[target], args.language, stamp, args.duo_ready)
    except (OSError, ValueError, RuntimeError, subprocess.CalledProcessError) as exc:
        print(f"Screenshot run failed: {exc}", file=sys.stderr)
        return 1
    print("\nDone: appstore/screenshots/raw/<device>/<language>/<scene>.png")
    return 0

if __name__ == "__main__":
    sys.exit(main())
