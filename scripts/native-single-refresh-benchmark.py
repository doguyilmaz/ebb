#!/usr/bin/env python3
"""Measure quiet, edited and reopened selected-folder checks on one helper at a time."""

import argparse
from contextlib import ExitStack
import ctypes
import hashlib
import importlib.util
import json
from pathlib import Path
import statistics
import subprocess
import tempfile
import time
from urllib.parse import urlencode


SPEC = importlib.util.spec_from_file_location("bound_refresh", Path(__file__).with_name("native-bound-refresh-benchmark.py"))
bound = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bound)
COUNTERS = ("start", "cpu_ns", "rss", "footprint", "peak_footprint", "read_bytes", "written_bytes", "wakeups")


class ProcessCounters(ctypes.Structure):
    _fields_ = [(name, ctypes.c_uint64) for name in COUNTERS]


def load_sampler(scratch):
    library = scratch / "counters.dylib"
    source = Path(__file__).with_name("qa") / "native-process-counters.c"
    subprocess.run(["/usr/bin/xcrun", "clang", "-O2", "-Wall", "-Wextra", "-Werror", "-dynamiclib",
                    str(source), "-o", str(library)], check=True, timeout=30)
    sample = ctypes.CDLL(str(library)).ebb_sample_process
    sample.argtypes = [ctypes.c_int, ctypes.POINTER(ProcessCounters)]
    sample.restype = ctypes.c_int

    def counters(pid):
        value = ProcessCounters()
        if sample(pid, ctypes.byref(value)) != 0:
            raise RuntimeError("could not sample the owned helper")
        return {name: getattr(value, name) for name in COUNTERS}

    return counters


def delta(initial, final):
    if initial["start"] != final["start"]:
        raise RuntimeError("helper identity changed during the measurement")
    values = {key: final[key] - initial[key] for key in ("cpu_ns", "read_bytes", "written_bytes", "wakeups")}
    if min(values.values()) < 0:
        raise RuntimeError("a cumulative helper counter decreased")
    return values


def identity(path):
    entry = path.stat()
    return entry.st_dev, entry.st_ino, entry.st_mtime_ns, entry.st_size


def observe(call, pid, sample, state, selection, previous):
    saved_path = state / "last.json"
    saved_identity = identity(saved_path)
    samples = [sample(pid)]
    start = time.perf_counter()
    call("storage/scans", {"root": selection["path"], "expectedRootIdentity": selection["identity"], "full": False})
    accepted = time.perf_counter()
    saved = None
    phases = {}

    def read():
        nonlocal saved
        if saved is None and identity(saved_path) != saved_identity:
            saved = time.perf_counter()
        status = call("status")
        observed = time.perf_counter()
        phase = (status["scan"].get("progress") or {}).get("phase")
        if status["scan"]["running"] and phase:
            phases.setdefault(phase, (observed - start) * 1000)
        samples.append(sample(pid))
        return status, observed

    status, observed = bound.until(read, lambda point: not point[0]["scan"]["running"], "scan did not finish")
    last = status.get("last")
    if (status["scan"].get("error") or not last or last["id"] == previous or
            (last["root"], last["rootIdentity"]) != (selection["path"], selection["identity"])):
        raise RuntimeError("refresh did not publish the selected source")
    if saved is None and identity(saved_path) != saved_identity:
        saved = time.perf_counter()
    after = samples[-1]
    time.sleep(1)
    settled = sample(pid)
    if {point["start"] for point in samples} != {settled["start"]}:
        raise RuntimeError("helper identity changed between sample points")
    row = {"acceptedMs": (accepted - start) * 1000,
           "observedSavedFileMs": None if saved is None else (saved - start) * 1000,
           "observedResultMs": (observed - start) * 1000, "firstObservedPhaseMs": phases,
           "walkMs": last["elapsed"] / 1e6, "incremental": last.get("incremental", False),
           "foldersRelisted": last.get("changed", 0) if last.get("incremental") else last["dirs"],
           "operation": delta(samples[0], after), "nextSecond": delta(after, settled),
           "rssBefore": samples[0]["rss"], "rssAfterSettling": settled["rss"],
           "peakSampledRSS": max(point["rss"] for point in samples),
           "footprintBefore": samples[0]["footprint"], "footprintAfterSettling": settled["footprint"],
           "lifetimePeakFootprint": settled["peak_footprint"]}
    return last, row


def pending(call, folders):
    return bound.until(lambda: call("status").get("changes"),
                       lambda value: value and value["ready"] and not value["lost"] and value["folders"] == folders,
                       "expected journal state did not arrive")


def scan_stages(home, scan_ids):
    prefix = "ebb scan timing "
    stages = {}
    for line in (home / "scan-timing.log").read_text().splitlines():
        _, found, sample = line.partition(prefix)
        if found:
            observed = json.loads(sample)
            if observed.get("published"):
                stages[observed["scanId"]] = observed["stageMs"]
    return [stages[scan_id] for scan_id in scan_ids]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("helper", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--folders", type=int, default=24_000)
    parser.add_argument("--runs", type=int, default=5)
    parser.add_argument("--scan-timing", action="store_true", help="read optional stage timing from the helper")
    args = parser.parse_args()
    if args.folders < 32 or args.runs < 3:
        parser.error("use at least 32 folders and three measured runs")
    binary = args.helper.resolve(strict=True)
    rows = {name: [] for name in ("quiet", "edited", "reopened")}
    with tempfile.TemporaryDirectory(prefix="ebb-single-refresh-") as directory:
        scratch = Path(directory).resolve()
        sample = load_sampler(scratch)
        fingerprint = scratch / "treefingerprint"
        repo = Path(__file__).resolve().parents[1]
        subprocess.run(["go", "build", "-o", str(fingerprint), "./scripts/qa/treefingerprint"], cwd=repo,
                       timeout=120, check=True)
        root = scratch / "SampleDisk"
        file = bound.seed(root, args.folders)
        for index in range(args.runs + 1):
            home = scratch / f"home-{index}"
            state = home / ".local/state/ebb"
            tree = state / "last.tree"
            with ExitStack() as helper:
                call, pid = bound.helper(helper, binary, home, scan_timing=args.scan_timing)
                selection = call("storage/selection", {"path": str(root)})
                full, _ = bound.scan(call, selection, None, full=True)
                warmed, _ = bound.scan(call, selection, full["id"])
                pending(call, 0)
                original_tree = identity(tree)
                quiet, quiet_row = observe(call, pid, sample, state, selection, warmed["id"])
                if quiet_row["foldersRelisted"] != 0 or not quiet_row["incremental"] or identity(tree) != original_tree:
                    raise RuntimeError("quiet check did not retain the immutable tree")
                content = bytes([65 + index % 26]) * ((2 + index % 4) << 20)
                file.write_bytes(content)
                written = time.perf_counter()
                pending(call, 1)
                journal_ms = (time.perf_counter() - written) * 1000
                edited, edited_row = observe(call, pid, sample, state, selection, quiet["id"])
                edited_row["observedJournalAfterWriteMs"] = journal_ms
                if not edited_row["incremental"] or edited_row["foldersRelisted"] != 1:
                    raise RuntimeError("edited refresh did not relist the changed folder")
                children = call("children?" + urlencode({"path": str(file.parent)}))["items"]
                item = next((item for item in children if item["path"] == str(file)), None)
                if not item or item["alloc"] != file.stat().st_blocks * 512:
                    raise RuntimeError("edited refresh did not publish the current file allocation")
                edited_tree = subprocess.check_output([str(fingerprint), str(tree)], timeout=30)
            with ExitStack() as helper:
                call, pid = bound.helper(helper, binary, home, scan_timing=args.scan_timing)
                if call("status")["last"]["id"] != edited["id"]:
                    raise RuntimeError("reopened helper lost the saved result")
                reopened, reopened_row = observe(call, pid, sample, state, selection, edited["id"])
                restored_tree = subprocess.check_output([str(fingerprint), str(tree)], timeout=30)
                if (reopened_row["incremental"] or edited_tree != restored_tree or reopened["files"] != args.folders + 1 or
                        hashlib.sha256(file.read_bytes()).digest() != hashlib.sha256(content).digest()):
                    raise RuntimeError("reopened full check disagreed with the edited refresh or fixture bytes")
            if index:
                if args.scan_timing:
                    stages = scan_stages(home, (quiet["id"], edited["id"], reopened["id"]))
                    for row, stage_ms in zip((quiet_row, edited_row, reopened_row), stages, strict=True):
                        row["helperStageMs"] = stage_ms
                for name, row in zip(rows, (quiet_row, edited_row, reopened_row), strict=True):
                    rows[name].append(row)
                    print(json.dumps({"scenario": name, "run": index, **row}), flush=True)
    medians = {name: statistics.median(row["observedResultMs"] for row in samples) for name, samples in rows.items()}
    args.output.write_text(json.dumps({"folders": args.folders, "runs": rows, "medianResultMs": medians}, indent=2) + "\n")


if __name__ == "__main__":
    main()
