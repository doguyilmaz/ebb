#!/usr/bin/env python3
"""Compare native helper stages using exclusively generated files."""
from pathlib import Path
import argparse
import hashlib
import json
import os
import random
import re
import shutil
import socket
import statistics
import subprocess
import tempfile
import time
from urllib.request import Request, urlopen

from qa.native_process_counters import delta, load_sampler

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("before", type=Path)
parser.add_argument("after", type=Path)
parser.add_argument("output", type=Path)
parser.add_argument("--layout", choices=("files", "folders", "deep"), default="files")
parser.add_argument("--repetitions", type=int, default=5)
parser.add_argument("--first", choices=("before", "after"), default="before")
args = parser.parse_args()
if args.repetitions < 3:
    parser.error("use at least three paired repetitions")
before, after = (p.resolve(strict=True) for p in (args.before, args.after))

def check(ok, message):
    if not ok:
        raise RuntimeError(message)

def api(port, token, route, data=None):
    headers = {"Authorization": "Bearer " + token, "Content-Type": "application/json"}
    req = Request(f"http://127.0.0.1:{port}/api/v1{route}", headers=headers, data=None if data is None else json.dumps(data).encode())
    with urlopen(req, timeout=30) as res:
        raw = res.read()
        return json.loads(raw) if raw else None

def until(probe, acceptable):
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        value = probe()
        if acceptable(value):
            return value
        time.sleep(.005)
    raise RuntimeError("owned helper did not reach the expected state")

def measure(fn):
    tick = time.perf_counter()
    result = fn()
    return result, (time.perf_counter() - tick) * 1000

def counter(output, label):
    match = re.search(rf"(?m)^\s*(\d+)\s+{re.escape(label)}$", output)
    check(match is not None, f"process resource data is missing: {label}")
    return int(match[1])

def tree_digest(fingerprint, tree):
    return subprocess.check_output([str(fingerprint), str(tree)], timeout=30).strip()

def state_size(path):
    return sum(file.stat().st_size for file in path.rglob("*") if file.is_file())

def sample(helper, home, root, pairs, content_digest, fingerprint, counters):
    temporary = home / "temporary"
    temporary.mkdir(parents=True, exist_ok=True)
    env = {"PATH": "/usr/bin:/bin", "TMPDIR": str(temporary), "EBB_HOME": str(home), "EBB_SANDBOX": "1", "LC_ALL": "C"}
    state = home / ".local/state/ebb"
    if state.exists():
        shutil.rmtree(state)
    cli, full_ms = measure(lambda: subprocess.run(
        ["/usr/bin/time", "-lp", str(helper), "scan", str(root), "--full", "--json"],
        env=env, capture_output=True, check=True, text=True, timeout=60))
    scan = json.loads(cli.stdout)
    check(scan["problems"] == 0, "fixture scan had read problems")
    meta = scan["meta"]
    check(meta["files"] == 55_000 + pairs * 2, "fixture scan did not enumerate all files")
    check(Path(meta["root"]).resolve() == root, "scan root differs from fixture")
    cpu = re.findall(r"(?m)^(user|sys)\s+([\d.]+)", cli.stderr)
    check(len(cpu) == 2, "process CPU data is missing")
    tree = state / "last.tree"
    tree_stat = tree.stat()
    row = {"fullMs": full_ms, "scanCPUSeconds": sum(float(value) for _, value in cpu),
           "scanPeakRSSBytes": counter(cli.stderr, "maximum resident set size"),
           "scanPeakFootprintBytes": counter(cli.stderr, "peak memory footprint"),
           "scanBlockInputs": counter(cli.stderr, "block input operations"),
           "scanBlockOutputs": counter(cli.stderr, "block output operations"),
           "filesPerSecond": meta["files"] * 1000 / full_ms, "walkMs": meta["elapsed"] / 1e6,
           "snapshotBytes": tree_stat.st_size, "scanStateBytes": state_size(state), "scannedBytes": meta["scanned"],
           "files": meta["files"], "dirs": meta["dirs"]}
    original_tree = tree_digest(fingerprint, tree)
    row["treeFingerprint"] = original_tree.decode("ascii")
    source = root / "matches/B"
    source_stat = source.stat()
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    with tempfile.TemporaryFile() as log:
        proc = subprocess.Popen([str(helper), "serve", "--port", str(port)], env=env,
                                stdin=subprocess.DEVNULL, stdout=log, stderr=log)
        try:
            resources = row["helperResources"] = {}

            def stage(name, action):
                start = counters(proc.pid)
                result, row[name + "Ms"] = measure(action)
                end = counters(proc.pid)
                resources[name] = delta(start, end) | {
                    "rssBefore": start["rss"], "rssAfter": end["rss"],
                    "footprintBefore": start["footprint"], "footprintAfter": end["footprint"],
                    "lifetimePeakFootprint": end["peak_footprint"],
                }
                return result

            def record():
                check(proc.poll() is None, "owned helper exited")
                f = state / "server.json"
                return json.loads(f.read_text()) if f.exists() else {}
            until(record, lambda value: value.get("pid") == proc.pid and value.get("port") == port)
            token = (state / "ui-token").read_text().strip()
            call = lambda route, data=None: api(port, token, route, data)
            initial = call("/status")
            check(initial["sandboxed"] and Path(initial["defaultRoot"]).resolve() == home,
                  "helper scope differs from the sandboxed fixture home")
            last_id = initial["last"]["id"]
            def incremental():
                call("/scans", {"root": str(root), "full": False})
                return until(lambda: call("/status"),
                             lambda value: not value["scan"]["running"] and (value["last"]["id"] != last_id or value["scan"].get("error")))
            updated = stage("unchangedRefresh", incremental)
            check(not updated["scan"].get("error"), "refresh failed")
            refreshed = updated["last"]
            row["incremental"] = refreshed.get("incremental", False)
            row["foldersRelisted"] = refreshed.get("changed", 0) if row["incremental"] else refreshed["dirs"]
            check(all(refreshed[field] == meta[field] for field in ("root", "files", "dirs", "scanned")),
                  "unchanged refresh changed the recorded totals")
            check(tree_digest(fingerprint, tree) == original_tree, "unchanged refresh changed the recorded nodes")
            refreshed_stat = tree.stat()
            row["reusedTreeFile"] = (os.path.samestat(tree_stat, refreshed_stat) and
                                     tree_stat.st_mtime_ns == refreshed_stat.st_mtime_ns)
            def duplicates():
                call("/duplicates", {"minSize": 1 << 20})
                return until(lambda: call("/duplicates"), lambda value: not value["running"])
            search = stage("exactDuplicates", duplicates)
            check(not search.get("error"), "exact search failed")
            result = search["result"]
            row["duplicateEngineMs"] = result["elapsed"] / 1e6
            check(result["verification"] == "stable-files-v1" and len(result["groups"]) == pairs, "unexpected exact matches")
            expected = {frozenset(str(root / f"matches/{side}/project-{i:03}.mov") for side in ("A", "B")): digest
                        for i, digest in enumerate(content_digest)}
            actual = {frozenset(copy["path"] for copy in group["copies"]): group["hash"] for group in result["groups"]}
            check(actual == expected, "exact copies differ from fixture")
            for group in result["groups"]:
                for copy in group["copies"]:
                    info = Path(copy["path"]).stat()
                    proof = copy["stamp"]
                    check((proof["dev"], proof["ino"], proof["size"], proof["modified"], proof["changed"], proof["links"])
                          == (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns, info.st_nlink),
                          "duplicate proof differs from the current fixture file")
            row["hashed"], row["matches"] = result["hashed"], pairs
            keepers = sorted(next(path for path in group if "/matches/A/" in path) for group in expected)
            extras = {next(path for path in group if "/matches/B/" in path) for group in expected}
            plan = stage("review", lambda: call("/plans", {"source": "ui", "duplicates": {"resultTime": result["time"], "keepPaths": keepers}}))
            check(plan["needsApproval"] and {item["path"] for item in plan["items"]} == extras and
                  all(item["action"]["kind"] == "trash" for item in plan["items"]), "review selection escaped fixture")
            call(f"/plans/{plan['id']}/approve", {})
            receipt = stage("trash", lambda: call(f"/plans/{plan['id']}/execute", {}))
            check(receipt["done"] == pairs and receipt["refused"] == 0 and receipt["failed"] == 0, "did not move exactly the extra copies")
            operations = receipt["ops"]
            check(len(operations) == pairs and {op["path"] for op in operations} == extras,
                  "receipts did not name the reviewed copies")
            trash = home / ".Trash"
            locations = {Path(op["trashUrl"]).resolve(strict=True) for op in operations}
            check(len(locations) == pairs and all(path.parent == trash for path in locations),
                  "reviewed copies moved outside the fixture Trash")
            check(all(Path(path).is_file() for path in keepers) and all(not Path(path).exists() for path in extras), "keeper or extra outcome differs")
            def restore(op):
                call(f"/ops/{op['id']}/undo", {})

            def restore_remaining():
                for op in operations[1:]:
                    restore(op)

            stage("restoreSingle", lambda: restore(operations[0]))
            stage("restoreRemaining", restore_remaining)
            check(not any(trash.iterdir()), "fixture Trash still contains items after Undo")
            for i, digest in enumerate(content_digest):
                for side in ("A", "B"):
                    check(hashlib.sha256((root / f"matches/{side}/project-{i:03}.mov").read_bytes()).hexdigest() == digest, "restored file bytes differ")
            row["workloadStateBytes"] = state_size(state)
            return row
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=8)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=8)
            # Trash and Undo change the fixture directory's mtime. Restore it
            # outside the timed stages so subsequent saved trees can be compared.
            os.utime(source, ns=(source_stat.st_atime_ns, source_stat.st_mtime_ns))

with tempfile.TemporaryDirectory(prefix="ebb-workload-") as space:
    scratch = Path(space).resolve()
    counters = load_sampler(scratch)
    fingerprint = scratch / "treefingerprint"
    repo = Path(__file__).resolve().parents[1]
    subprocess.run(["go", "build", "-o", str(fingerprint), "./scripts/qa/treefingerprint"], cwd=repo, check=True, timeout=120)
    home = scratch / "home"
    root = home / "SampleDisk"
    for i in range(275):
        folder = root / f"work-{i:03}"
        folder.mkdir(parents=True)
        leaf = folder
        for j in range(200):
            if args.layout == "folders":
                leaf = folder / f"segment-{j:03}"
                leaf.mkdir()
                path = leaf / "project-note.txt"
            else:
                if args.layout == "deep" and j % 10 == 0:
                    leaf = leaf / f"level-{j // 10:02}"
                    leaf.mkdir()
                path = leaf / f"project-note-{j:03}.txt"
            path.write_bytes(b"Fixture\n" if j % 4 == 0 else b"")
    for side in ("A", "B"):
        (root / "matches" / side).mkdir(parents=True)
    rng = random.Random(454)
    count = 16
    digests = []
    for i in range(count):
        data = rng.randbytes((5 << 18) + i)
        digests.append(hashlib.sha256(data).hexdigest())
        for side in ("A", "B"):
            (root / f"matches/{side}/project-{i:03}.mov").write_bytes(data)
    variants = {"before": before, "after": after}
    order = (args.first, "before" if args.first == "after" else "after")
    result = {name: [] for name in variants}
    for name in order:
        sample(variants[name], home, root, count, digests, fingerprint, counters)
    for i in range(args.repetitions):
        for name in (order if i % 2 == 0 else reversed(order)):
            row = sample(variants[name], home, root, count, digests, fingerprint, counters)
            print(json.dumps({"sample": i + 1, "variant": name, **row}), flush=True)
            result[name].append(row)
        check(all(result["before"][-1][field] == result["after"][-1][field]
                  for field in ("files", "dirs", "scannedBytes", "matches", "treeFingerprint")),
              "the two helpers measured different fixture results")
    report = {"configuration": "Local filesystem, warm metadata cache, fresh full-scan process per sample, then scoped helper API.",
              "layout": args.layout, "first": args.first,
              "helperSHA256": {name: hashlib.sha256(binary.read_bytes()).hexdigest() for name, binary in variants.items()},
              "samples": result,
              "median": {name: {metric: statistics.median(row[metric] for row in rows)
                                for metric, value in rows[0].items() if isinstance(value, (int, float))}
                         for name, rows in result.items()}}
    args.output.write_text(json.dumps(report, indent=2) + "\n")
