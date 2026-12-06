#!/usr/bin/env python3
"""Compare app inspection with the same generated LaunchAgent evidence."""

import argparse
from contextlib import ExitStack
import hashlib
import json
from pathlib import Path
import plistlib
import runpy
import statistics
import tempfile
import time
import uuid

from qa.native_process_counters import delta, load_sampler


bound = runpy.run_path(str(Path(__file__).with_name("native-bound-refresh-benchmark.py")))


def seed(home, unrelated, other_apps):
    app = home / "Applications/Harbor Studio.app"
    program = app / "Contents/MacOS/RenderWorker"
    program.parent.mkdir(parents=True)
    program.write_bytes(b"owned metadata fixture\n")
    program.chmod(0o700)
    (app / "Contents/Info.plist").write_bytes(plistlib.dumps({
        "CFBundleIdentifier": "org.fixture.HarborStudio", "CFBundleName": "Harbor Studio",
        "CFBundleExecutable": program.name, "CFBundlePackageType": "APPL",
    }))
    for index in range(other_apps):
        name = f"Neighbor {index:03}"
        info = app.parent / (name + ".app") / "Contents/Info.plist"
        info.parent.mkdir(parents=True)
        info.write_bytes(plistlib.dumps({"CFBundleName": name, "CFBundleIdentifier": f"org.fixture.Neighbor{index}"}))
    agents = home / "Library/LaunchAgents"
    agents.mkdir(parents=True, mode=0o700)

    def configure(name, label, target):
        path = agents / name
        path.write_bytes(plistlib.dumps({"Label": label, "Program": str(target)}))
        path.chmod(0o600)

    configure("daily-render-worker.plist", "org.fixture.HarborStudio.worker", program)
    configure("scheduled-export.plist", "org.fixture.PersonalSchedule", program)
    for index in range(unrelated):
        configure(f"unrelated-{index:03}.plist", f"org.fixture.Other{index:03}.worker", "/usr/bin/true")
    return app, agents, program


def inspect(call, pid, app, agents, program, counters, expected_apps):
    before = counters(pid)
    start = time.perf_counter_ns()
    catalogue = call("apps/catalogue", {})
    catalogue_ms = (time.perf_counter_ns() - start) / 1e6
    catalogue_resources = delta(before, counters(pid))
    if not catalogue["complete"] or len(catalogue["apps"]) != expected_apps:
        raise RuntimeError("the owned application library is incomplete")
    entry = next(item for item in catalogue["apps"] if item["path"] == str(app))
    identifier = uuid.uuid4().hex
    before = counters(pid)
    start = time.perf_counter_ns()
    call("apps/inspections", {"id": identifier, "path": str(app),
                             "expectedMetadataRevision": entry["metadataRevision"]})
    inspection = call("apps/inspections/" + identifier + "?wait=1")
    elapsed = (time.perf_counter_ns() - start) / 1e6
    after = counters(pid)
    if inspection["state"] != "ready" or not inspection["report"]["complete"]:
        raise RuntimeError("the owned inspection is incomplete")
    evidence = {}
    for item in inspection["report"]["locations"]:
        path = Path(item["path"])
        if path.parent != agents:
            continue
        agent = item.get("launchAgent") or {}
        evidence[path.name] = item["state"], agent.get("match"), agent.get("target"), item.get("uncertain")
    expected = {
        "daily-render-worker.plist": ("measured", "verified", str(program), False),
        "scheduled-export.plist": ("kept", "program-path", str(program), True),
    }
    if evidence != expected or call("status").get("last") is not None:
        raise RuntimeError("the measured and kept evidence differs from the fixture")
    return {
        "catalogueMs": catalogue_ms, "catalogueResources": catalogue_resources,
        "wallMs": elapsed, "resources": delta(before, after), "rss": after["rss"],
        "footprint": after["footprint"], "lifetimePeakFootprint": after["peak_footprint"],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--unrelated", type=int, default=128)
    parser.add_argument("--other-apps", type=int, default=0)
    parser.add_argument("--repetitions", type=int, default=7)
    args = parser.parse_args()
    if not 0 <= args.unrelated <= 254 or args.repetitions < 3:
        parser.error("use 0–254 unrelated plists and at least three pairs")

    if not 0 <= args.other_apps <= 2048:
        parser.error("use 0–2048 other fixture apps")

    binaries = {name: path.resolve(strict=True) for name, path in (("before", args.before), ("after", args.after))}
    rows = {name: [] for name in binaries}
    with tempfile.TemporaryDirectory(prefix="ebb-agent-discovery-") as directory, ExitStack() as processes:
        scratch = Path(directory).resolve()
        counters = load_sampler(scratch)
        cases = {}
        for name, binary in binaries.items():
            home = scratch / name
            app, agents, program = seed(home, args.unrelated, args.other_apps)
            call, pid = bound["helper"](processes, binary, home)
            cases[name] = call, pid, app, agents, program, counters, args.other_apps + 1

        for iteration in range(args.repetitions + 1):
            for name in (cases if iteration % 2 else reversed(cases)):
                result = inspect(*cases[name])
                if iteration:
                    rows[name].append(result)
                    print(json.dumps({"variant": name, "iteration": iteration, **result}), flush=True)

    report = {
        "unrelatedPlists": args.unrelated, "libraryApps": args.other_apps + 1,
        "helperSHA256": {name: hashlib.sha256(path.read_bytes()).hexdigest() for name, path in binaries.items()},
        "samples": rows,
        "medianWallMs": {name: statistics.median(row["wallMs"] for row in series) for name, series in rows.items()},
    }
    args.output.write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    main()
