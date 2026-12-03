#!/usr/bin/env python3
"""Measure Stop on a wide, generated APFS folder with two packaged helpers."""

import argparse
from contextlib import ExitStack
import hashlib
import json
from pathlib import Path
import runpy
import statistics
import subprocess
import tempfile
import time

from qa.native_process_counters import delta, load_sampler


bound = runpy.run_path(str(Path(__file__).with_name("native-bound-refresh-benchmark.py")))


def fingerprint(path):
    stat = path.stat()
    return stat.st_ino, stat.st_mtime_ns, hashlib.sha256(path.read_bytes()).hexdigest()


def stop(call, pid, selection, folders, last, files, counters):
    call("storage/scans", {"root": selection["path"], "expectedRootIdentity": selection["identity"], "full": True})
    active = bound["until"](
        lambda: call("scans/current"),
        lambda value: value["running"] and (value.get("progress") or {}).get("dirs", 0) >= folders + 1,
        "scan did not report the wide folder listing while still active",
    )
    before = counters(pid)
    started = time.perf_counter_ns()
    call("scans/current", method="DELETE")
    acknowledged = time.perf_counter_ns()
    stopped = bound["until"](
        lambda: call("scans/current"), lambda value: not value["running"], "the scoped scan did not stop",
    )
    finished = time.perf_counter_ns()
    after = counters(pid)
    status = call("status")
    if stopped.get("error") or status["last"] != last:
        raise RuntimeError("stopping changed or replaced the earlier scan")
    if "stopped" in stopped and (stopped["stopped"] is not True or status["scan"].get("stopped") is not True):
        raise RuntimeError("the scan and workspace disagree about the cancellation")
    if any(fingerprint(path) != saved for path, saved in files.items()):
        raise RuntimeError("stopping rewrote the earlier scan files")
    return {
        "ackMs": (acknowledged - started) / 1e6,
        "stopMs": (finished - started) / 1e6,
        "stopReported": stopped.get("stopped"),
        "dirsAtRequest": active["progress"]["dirs"],
        "filesAtRequest": active["progress"].get("files", 0),
        "resources": delta(before, after),
        "rssBefore": before["rss"],
        "rssAfter": after["rss"],
        "footprintBefore": before["footprint"],
        "footprintAfter": after["footprint"],
        "lifetimePeakFootprint": after["peak_footprint"],
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--folders", type=int, default=60_000)
    parser.add_argument("--repetitions", type=int, default=7)
    args = parser.parse_args()
    if not 5_000 <= args.folders <= 250_000 or args.repetitions < 3:
        parser.error("choose 5,000–250,000 folders and at least three pairs")

    binaries = {name: path.resolve(strict=True) for name, path in (("before", args.before), ("after", args.after))}
    rows = {name: [] for name in binaries}
    retried = {}
    with tempfile.TemporaryDirectory(prefix="ebb-scan-stop-") as directory, ExitStack() as processes:
        scratch = Path(directory).resolve()
        counters = load_sampler(scratch)
        reader = scratch / "treefingerprint"
        subprocess.run(["go", "build", "-o", str(reader), "./scripts/qa/treefingerprint"],
                       cwd=Path(__file__).resolve().parents[1], check=True, timeout=60)
        previous = scratch / "Previous"
        previous.mkdir()
        (previous / "kept.txt").write_text("Earlier scan\n")
        root = scratch / "Wide"
        root.mkdir()
        for index in range(args.folders):
            folder = root / f"project-{index:06}"
            folder.mkdir()
            (folder / "notes.txt").touch()

        cases = {}
        for name, binary in binaries.items():
            home = scratch / name
            call, pid = bound["helper"](processes, binary, home)
            location = call("storage/selection", {"path": str(previous)})
            baseline, _ = bound["scan"](call, location, None, full=True)
            selection = call("storage/selection", {"path": str(root)})
            state = home / ".local/state/ebb"
            files = {state / item: fingerprint(state / item) for item in ("last.json", "last.tree")}
            cases[name] = (call, pid, selection, baseline, files)

        for iteration in range(args.repetitions + 1):
            order = cases if iteration % 2 else reversed(cases)
            for name in order:
                call, pid, selection, baseline, files = cases[name]
                result = stop(call, pid, selection, args.folders, baseline, files, counters)
                if iteration:
                    rows[name].append(result)
                    print(json.dumps({"variant": name, "iteration": iteration, **result}), flush=True)

        for name, (call, _, selection, baseline, files) in cases.items():
            scan, elapsed = bound["scan"](call, selection, baseline["id"], full=True)
            if call("status")["scan"].get("stopped"):
                raise RuntimeError("the full retry still reports the previous cancellation")
            if scan["files"] != args.folders or scan["dirs"] != args.folders + 1 or scan.get("readCoverage"):
                raise RuntimeError("the full retry missed generated files or reported read problems")
            tree = next(path for path in files if path.suffix == ".tree")
            digest = subprocess.check_output([str(reader), str(tree)], text=True, timeout=30).strip()
            retried[name] = {"elapsedMs": elapsed, "files": scan["files"], "dirs": scan["dirs"], "tree": digest}
        if retried["before"]["tree"] != retried["after"]["tree"]:
            raise RuntimeError("the full retries produced different saved trees")

    report = {
        "folders": args.folders,
        "helperSHA256": {name: hashlib.sha256(path.read_bytes()).hexdigest() for name, path in binaries.items()},
        "samples": rows,
        "medianStopMs": {name: statistics.median(row["stopMs"] for row in series) for name, series in rows.items()},
        "fullRetry": retried,
    }
    args.output.write_text(json.dumps(report, indent=2) + "\n")


if __name__ == "__main__":
    main()
