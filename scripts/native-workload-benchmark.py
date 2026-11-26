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

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("before", type=Path)
parser.add_argument("after", type=Path)
parser.add_argument("output", type=Path)
parser.add_argument("--layout", choices=("files", "folders", "deep"), default="files")
parser.add_argument("--repetitions", type=int, default=5)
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

def sample(helper, home, root, pairs, content_digest, fingerprint):
    env = os.environ | {"EBB_HOME": str(home), "EBB_SANDBOX": "1", "LC_ALL": "C"}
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
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    with tempfile.TemporaryFile() as log:
        proc = subprocess.Popen([str(helper), "serve", "--port", str(port)], env=env,
                                stdin=subprocess.DEVNULL, stdout=log, stderr=log)
        try:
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
            updated, row["unchangedRefreshMs"] = measure(incremental)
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
            search, row["exactDuplicatesMs"] = measure(duplicates)
            check(not search.get("error"), "exact search failed")
            result = search["result"]
            check(result["verification"] == "stable-files-v1" and len(result["groups"]) == pairs, "unexpected exact matches")
            expected = {frozenset(str(root / f"matches/{side}/project-{i:03}.mov") for side in ("A", "B")) for i in range(pairs)}
            actual = {frozenset(copy["path"] for copy in group["copies"]) for group in result["groups"]}
            check(actual == expected, "exact copies differ from fixture")
            row["hashed"], row["matches"] = result["hashed"], pairs
            keepers = sorted(next(path for path in group if "/matches/A/" in path) for group in expected)
            extras = {next(path for path in group if "/matches/B/" in path) for group in expected}
            plan, row["reviewMs"] = measure(lambda: call("/plans", {"source": "ui", "duplicates": {"resultTime": result["time"], "keepPaths": keepers}}))
            check(plan["needsApproval"] and {item["path"] for item in plan["items"]} == extras and
                  all(item["action"]["kind"] == "trash" for item in plan["items"]), "review selection escaped fixture")
            call(f"/plans/{plan['id']}/approve", {})
            receipt, row["trashMs"] = measure(lambda: call(f"/plans/{plan['id']}/execute", {}))
            check(receipt["done"] == pairs and receipt["refused"] == 0 and receipt["failed"] == 0, "did not move exactly the extra copies")
            operations = receipt["ops"]
            check(len(operations) == pairs and {op["path"] for op in operations} == extras,
                  "receipts did not name the reviewed copies")
            trash = home / ".Trash"
            locations = {Path(op["trashUrl"]).resolve(strict=True) for op in operations}
            check(len(locations) == pairs and all(path.parent == trash for path in locations),
                  "reviewed copies moved outside the fixture Trash")
            check(all(Path(path).is_file() for path in keepers) and all(not Path(path).exists() for path in extras), "keeper or extra outcome differs")
            _, row["restoreSingleMs"] = measure(lambda: call(f"/ops/{operations[0]['id']}/undo", {}))
            for op in operations[1:]:
                call(f"/ops/{op['id']}/undo", {})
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

with tempfile.TemporaryDirectory(prefix="ebb-workload-") as space:
    scratch = Path(space).resolve()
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
    result = {name: [] for name in variants}
    for name, binary in variants.items():
        sample(binary, home, root, count, digests, fingerprint)
    for i in range(args.repetitions):
        for name in (variants if i % 2 == 0 else reversed(variants)):
            row = sample(variants[name], home, root, count, digests, fingerprint)
            print(json.dumps({"sample": i + 1, "variant": name, **row}), flush=True)
            result[name].append(row)
        check(all(result["before"][-1][field] == result["after"][-1][field]
                  for field in ("files", "dirs", "scannedBytes", "matches")),
              "the two helpers measured different fixture results")
    report = {"configuration": "Local filesystem, warm metadata cache, fresh full-scan process per sample, then scoped helper API.",
              "layout": args.layout,
              "samples": result, "median": {name: {metric: statistics.median(row[metric] for row in rows) for metric in rows[0]} for name, rows in result.items()}}
    args.output.write_text(json.dumps(report, indent=2) + "\n")
