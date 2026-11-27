#!/usr/bin/env python3
"""Compare allocation reports after pointer and Accessibility navigation on macOS."""

import argparse
import json
from pathlib import Path
import re
import runpy
import subprocess
import tempfile
import uuid


MODES = ("pointer", "ax", "ax-tree", "idle")
STACKS = re.compile(r"^STACK OF (\d+) INSTANCES OF '[^\n]+':\n(.*?)^====", re.M | re.S)
TOTALS = re.compile(r"(\d+) leaks? for (\d+) total leaked bytes")
SCRIPT = Path(__file__).resolve()


def read_snapshot(directory, name):
    report = (directory / f"{name}.txt").read_text()
    totals = TOTALS.search(report)
    if totals is None:
        raise RuntimeError(f"Missing allocation totals for {name}")
    groups = [(int(count), stack) for count, stack in STACKS.findall(report)]
    return {
        "reportedBlocks": int(totals[1]),
        "reportedBytes": int(totals[2]),
        "chartRetirementRoots": sum(count for count, stack in groups if "DiskMapNSView.retireAccessibility" in stack),
        "appKitElementTeardownRoots": sum(count for count, stack in groups if "[NSAccessibilityElement dealloc]" in stack),
        "stackLoggingWarning": "circular parent reference" in report,
        "process": json.loads((directory / f"{name}.json").read_text()),
    }


def collect(directory, output, mode, cycles):
    lines = dict(line.split(" ", 1) for line in output.splitlines()
                 if line.startswith(("VISITS ", "ELAPSED ")))
    visits = lines.get("VISITS", "").split(",")
    expected = ["Storage", "Storage"] if mode == "idle" else ["Browse", "Storage"]
    if visits != expected * cycles:
        raise RuntimeError(f"Unverified destination in {mode} run")
    children = next((line.removeprefix("AX CHILDREN ") for line in output.splitlines() if line.startswith("AX CHILDREN ")), "")
    child_counts = [int(count) for count in children.split(",") if count]
    if mode == "ax-tree" and (len(child_counts) != len(visits) or min(child_counts) < 1):
        raise RuntimeError("Missing accessible chart branches")
    snapshots = {name: read_snapshot(directory, name) for name in ("before", "after-first", "after", "helper")
                 if (directory / f"{name}.json").exists()}
    if snapshots["before"]["process"]["start"] != snapshots["after"]["process"]["start"]:
        raise RuntimeError("Desktop process changed during the run")
    return {"mode": mode, "roundTrips": cycles, "visibleDestinations": visits, "accessibleBranches": child_counts,
            "elapsedSeconds": float(lines["ELAPSED"]), "snapshots": snapshots}


def measure(app, trials):
    shared = runpy.run_path(str(SCRIPT.with_name("native-launch-benchmark.py")))
    bundle_id = "com.doguyilmaz.ebb.allocationqa." + uuid.uuid4().hex
    with tempfile.TemporaryDirectory(prefix="ebb-map-allocation-") as directory:
        scratch = Path(directory).resolve()
        probe = scratch / "map-allocation-probe"
        shared["run_command"]("/usr/bin/xcrun", "swiftc", "-swift-version", "6", "-parse-as-library", "-O",
                              SCRIPT.parent / "qa/native-map-allocation-probe.swift", "-o", probe, timeout=120)
        try:
            staged, build = shared["stage_app"](app, scratch, bundle_id, ("wide",))
            home = scratch / "saved"
            helper = staged / "Contents/Helpers/ebb"
            fixture = shared["seed_fixture"](home, shared["SCENARIOS"]["wide"], helper, scratch)
            original = shared["fingerprint"](fixture)
            results = []
            for index, (mode, cycles) in enumerate(trials):
                output = scratch / f"trial-{index}"
                output.mkdir()
                capture = shared["run_command"](probe, staged, home, shared["available_port"](), scratch,
                                                mode, str(cycles), output).decode()
                if shared["fingerprint"](fixture) != original:
                    raise RuntimeError("A generated file or saved snapshot changed")
                results.append(collect(output, capture, mode, cycles))
            return {"version": build["version"], "build": build["build"], "scannedFiles": build["scenarios"]["wide"]["files"],
                    "sourceFingerprintChecked": True, "helperExitedAfterEachQuit": True, "runs": results}
        finally:
            subprocess.run(["/usr/bin/defaults", "delete", bundle_id], capture_output=True, check=False)


def trial(value):
    mode, _, count = value.partition(":")
    try:
        cycles = int(count)
    except ValueError:
        cycles = 0
    if mode not in MODES or not 1 <= cycles <= 20:
        raise argparse.ArgumentTypeError("Choose pointer, ax, ax-tree or idle followed by :1 through :20")
    return mode, cycles


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("--trial", type=trial, action="append", help="repeat to specify input path and round trips")
    args = parser.parse_args()
    trials = args.trial or [("pointer", 20), ("ax", 20), ("idle", 20), ("ax", 20), ("pointer", 20)]
    print(json.dumps(measure(args.app.resolve(strict=True), trials), indent=2))
