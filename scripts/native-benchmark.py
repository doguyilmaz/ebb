#!/usr/bin/env python3
"""Read-only native/service comparison on a generated, disposable APFS fixture."""
import argparse
import datetime
import json
import hashlib
import math
import os
from pathlib import Path
import statistics
import subprocess
import tempfile

REPO = Path(__file__).resolve().parents[1]


def run(args, env=None):
    result = subprocess.run(args, cwd=REPO, env=env, capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError(f"{args[0]} failed ({result.returncode})\n{result.stdout[-3000:]}\n{result.stderr[-3000:]}")
    return result.stdout.strip()


def rows(output):
    return [json.loads(line) for line in output.splitlines() if line.startswith('{"')]


def fixture(root):
    root.mkdir()
    for i in range(240):
        directory = root / f"project-{i:03d}"
        directory.mkdir()
        for j in range(100):
            with (directory / f"item-{j:03d}.bin").open("wb") as output:
                output.write(bytes((j % 4) * 1024))
                if j % 10 == 0:
                    output.truncate(2 * 1024 * 1024 + j)
        os.link(directory / "item-001.bin", directory / "hard link.bin")
    os.symlink(root / "project-000", root / "directory link")
    (root / "empty").mkdir()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=REPO / "dist/benchmarks/native.json")
    parser.add_argument("--repetitions", type=int, default=7)
    args = parser.parse_args()
    if args.repetitions < 3:
        parser.error("use at least three repetitions")
    run(["swift", "build", "--package-path", "macos", "-c", "release", "--product", "EbbBenchmark"])
    swift = REPO / "macos/.build/release/EbbBenchmark"
    with tempfile.TemporaryDirectory(prefix="ebb-native-comparison-") as temporary:
        root = Path(temporary) / "fixture"
        fixture(root)
        env = dict(os.environ, EBB_NATIVE_BENCH_ROOT=str(root), EBB_NATIVE_BENCH_REPS=str(args.repetitions), EBB_NATIVE_BENCH_SLICE=str(Path(temporary) / "slice.json"), EBB_NATIVE_BENCH_SWIFT=str(swift))
        results = rows(run(["go", "test", "-count=1", "-run", "^TestNativeComparison$", "-v", "./internal/walk"], env))
        results += rows(run([str(swift), str(root), str(args.repetitions)], env))
        comparable = [r["totals"] for r in results if "totals" in r]
        if not comparable or any(t != comparable[0] for t in comparable):
            raise RuntimeError("raw readers disagree on metadata; timings are not a valid comparison")
        results += rows(run(["go", "test", "-count=1", "-run", "^TestNativeAPIComparison$", "-v", "./internal/server"], env))
        results += rows(run(["go", "test", "-count=1", "-run", "^TestNative(PlistComparison|StringsPreservesBinaryPlistStringSemantics)$", "-v", "./internal/plist"], env))
    for row in results:
        ordered = sorted(row["milliseconds"])
        row["medianMs"] = statistics.median(ordered)
        row["p95Ms"] = ordered[math.ceil(len(ordered) * 0.95) - 1]
        row["samples"] = len(ordered)
    report = {
        "sourceHashes": {str(path.relative_to(REPO)): hashlib.sha256(path.read_bytes()).hexdigest() for pattern in ["internal/walk/*.go", "internal/walk/bulk_darwin.*", "internal/plist/*", "internal/server/native_compare_test.go", "macos/Sources/EbbBenchmark/*.swift", "macos/Sources/CEbbFilesystem/shared.c"] for path in REPO.glob(pattern) if path.is_file()},
        "revisionNote": "Measured checked out source tree; commit identifies its base. Source hashes include any uncommitted changes.",
        "measuredAtUTC": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "commit": run(["git", "rev-parse", "HEAD"]),
        "hardware": {"cpu": run(["sysctl", "-n", "machdep.cpu.brand_string"]), "memoryBytes": int(run(["sysctl", "-n", "hw.memsize"])), "logicalCPUs": int(run(["sysctl", "-n", "hw.logicalcpu"]))},
        "os": run(["sw_vers"]), "go": run(["go", "version"]), "swift": run(["swift", "--version"]),
        "configuration": "Go default optimized build; CGO C reader -O2; Swift release; sequential warm runs with one untimed warm-up per mode",
        "fixture": "240 directories x 100 files, 240 hard links, one directory symlink and one empty directory. Files mix 0/1/2/3 KiB writes and sparse 2 MiB logical lengths. 24,240 regular-file entries; UTF-8 names; APFS local temporary directory.",
        "limits": ["Raw enumeration is not full scan parity: Swift candidate does not build a tree, deduplicate hard links/clones, run detectors, persist or implement guards.", "Go full scan reports symlinks in its file count and deduplicates hard-link allocation. Raw readers sum regular-file entries including hard-link duplicates.", "Peak RSS is a cumulative process high watermark, not incremental allocation or independently isolated per-mode memory. Do not rank the modes by these values.", "API results exclude browser rendering, network outside loopback, startup and cold caches. Go and Swift verification costs differ. The Swift HTTP row uses the actual EbbClient/URLSession path.", "Seven samples only provide a coarse tail estimate. Results describe this generated fixture and machine, not a whole-disk/FDA/clone/sparse-volume performance guarantee.", "Plist rows read 64 generated binary Info.plist-like files, including date/data/nested values. App metadata cache is intentionally bypassed; this models first discovery, not every page revisit."],
        "results": results,
    }
    output = args.output.resolve()
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2) + "\n")
    for row in results:
        print(f"{row['kind']}: median {row['medianMs']:.3f} ms, p95 {row['p95Ms']:.3f} ms ({row['samples']} samples)")
    print(f"Report: {output}")


if __name__ == "__main__":
    main()
