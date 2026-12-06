#!/usr/bin/env python3
"""Compare the bundled Large files endpoint on a generated, selected APFS folder."""

import argparse
from contextlib import ExitStack
from hashlib import sha256
import importlib.util
import json
import os
from pathlib import Path
import statistics
import tempfile
import time
from urllib.parse import urlencode

from qa.native_process_counters import delta, load_sampler


SPEC = importlib.util.spec_from_file_location("bound_refresh", Path(__file__).with_name("native-bound-refresh-benchmark.py"))
bound = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(bound)


def fingerprint(path):
    stamp = path.stat()
    digest = sha256()
    with path.open("rb") as file:
        for chunk in iter(lambda: file.read(1 << 20), b""):
            digest.update(chunk)
    return stamp.st_ino, stamp.st_mtime_ns, stamp.st_size, digest.hexdigest()


def seed(root, groups):
    projects, media = root / "Projects", root / "Media"
    media.mkdir(parents=True)
    for group in range(groups):
        batch = projects / f"Batch-{group:04}"
        for index in range(140):
            project = batch / f"Work-{index:03}"
            project.mkdir(parents=True)
            (project / "Notes.txt").write_bytes(b"Owned test notes." * 32)
    sources, older = [], set()
    for index in range(260):
        file = media / f"Clip-{index:04}.mov"
        byte = bytes([index % 251])
        if index < 2:
            block = byte * (1 << 20)
            with file.open("wb") as stream:
                for _ in range(104 + index):
                    stream.write(block)
        else:
            file.write_bytes(byte * ((320 + 16 * (index % 5)) * 4096))
        sources.append(file)
        if index % 3 == 0:
            stamp = 1_600_000_000
            os.utime(file, (stamp, stamp))
            older.add(file)
    return projects, media, sources, older


def measure(call, pid, sample, route, expected, requests):
    initial = sample(pid)
    timings = []
    for _ in range(requests):
        start = time.perf_counter_ns()
        response = call(route)
        timings.append((time.perf_counter_ns() - start) / 1e6)
        if response != expected:
            raise RuntimeError("ordered Large files response changed during measurement")
    final = sample(pid)
    return delta(initial, final) | {
        "wallMs": timings, "rssBefore": initial["rss"], "rssAfter": final["rss"],
        "footprintBefore": initial["footprint"], "footprintAfter": final["footprint"],
        "lifetimePeakFootprint": final["peak_footprint"],
    }


def runs(args, scratch):
    sample = load_sampler(scratch)
    root = scratch / "SampleDisk"
    projects, media, sources, older = seed(root, args.groups)
    expected_files = args.groups * 140 + len(sources)
    before = {file: fingerprint(file) for file in sources}
    workloads = {
        "default": (root, 2000, 0, 100 << 20, set(sources[:2])),
        "root": (root, 2000, 0, 1 << 20, set(sources)),
        "older": (root, 50, 365, 1 << 20, older),
        "folded": (projects, 2000, 0, 1 << 20, set()),
        "media": (media, 2000, 0, 1 << 20, set(sources)),
    }
    sides = {"before": args.before, "after": args.after}
    rows = {name: [] for name in workloads}
    with ExitStack() as stack:
        scan_processes = stack.enter_context(ExitStack())
        helpers, scans, saved = {}, {}, {}
        for side, binary in sides.items():
            home = scratch / side
            call, pid = bound.helper(scan_processes, binary.resolve(strict=True), home)
            helpers[side] = (call, pid)
            selection = call("storage/selection", {"path": str(root)})
            scan, _ = bound.scan(call, selection, None, full=True)
            if scan["files"] != expected_files:
                raise RuntimeError("scan did not include the complete fixture")
            scans[side] = scan
            state = home / ".local/state/ebb"
            for name in ("last.json", "last.tree"):
                saved[state / name] = fingerprint(state / name)
        if args.reopen:
            scan_processes.close()
            for side, binary in sides.items():
                helpers[side] = bound.helper(stack, binary.resolve(strict=True), scratch / side)
                if helpers[side][0]("status")["last"] != scans[side]:
                    raise RuntimeError("fresh helper did not reopen the same scan")
        verified = {}
        for name, (path, limit, age, minimum, eligible) in workloads.items():
            route = "files?" + urlencode({"path": path, "limit": limit, "olderThanDays": age, "minSize": minimum})
            baseline = helpers["before"][0](route)
            paths = {Path(item["path"]) for item in baseline["items"]}
            sizes = [item["alloc"] for item in baseline["items"]]
            if (Path(baseline["path"]) != path or len(paths) != min(limit, len(eligible))
                    or not paths <= eligible or len(sizes) != len(paths)
                    or sizes != sorted(sizes, reverse=True) or any(size < minimum for size in sizes)):
                raise RuntimeError(f"unexpected Large files result for {name}")
            verified[name] = (route, baseline)
        order = [args.first, "after" if args.first == "before" else "before"]
        names = list(verified)
        for iteration in range(args.pairs + 1):
            offset = iteration % len(names)
            for workload_position, name in enumerate(names[offset:] + names[:offset], start=1):
                route, baseline = verified[name]
                for position, side in enumerate(order, start=1):
                    call, pid = helpers[side]
                    row = measure(call, pid, sample, route, baseline, args.requests)
                    rows[name].append(dict(side=side, pair=iteration, position=position, workloadPosition=workload_position, **row))
            order.reverse()
            print(f"Pair {iteration}: all five ordered responses matched", flush=True)
        for side, (call, _) in helpers.items():
            if call("status")["last"] != scans[side]:
                raise RuntimeError("a read changed the scan metadata")
        if any(fingerprint(file) != stamp for file, stamp in (before | saved).items()):
            raise RuntimeError("a read changed a fixture file or saved scan")
    medians = {
        name: {
            side: {
                "wallMs": statistics.median(statistics.median(row["wallMs"]) for row in samples if row["side"] == side and row["pair"]),
                "cpuMs": statistics.median(row["cpu_ns"] / args.requests / 1e6 for row in samples if row["side"] == side and row["pair"]),
            } for side in sides
        } for name, samples in rows.items()
    }
    return {"files": expected_files, "groups": args.groups, "pairs": args.pairs, "first": args.first, "reopened": args.reopen,
            "requestsPerSample": args.requests,
            "helpers": {side: {"directories": scan["dirs"], "scannedBytes": scan["scanned"]} for side, scan in scans.items()},
            "mediansPerRequest": medians, "runs": rows}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--groups", type=int, default=400)
    parser.add_argument("--pairs", type=int, default=7)
    parser.add_argument("--requests", type=int, default=15)
    parser.add_argument("--first", choices=("before", "after"), default="before")
    parser.add_argument("--reopen", action="store_true", help="measure fresh helpers after they reopen the saved scans")
    args = parser.parse_args()
    if args.groups < 1 or args.pairs < 3 or args.requests < 1:
        parser.error("use at least one group, three pairs and one request per sample")
    if args.output.exists():
        parser.error("choose a new output file")
    with tempfile.TemporaryDirectory(prefix="ebb-large-files-") as directory:
        output = runs(args, Path(directory).resolve())
    with args.output.open("x") as file:
        json.dump(output, file, indent=2)
        file.write("\n")
    print(json.dumps(output["mediansPerRequest"]))


if __name__ == "__main__":
    main()
