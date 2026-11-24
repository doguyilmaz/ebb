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
parser.add_argument("--layout", choices=("files", "folders"), default="files")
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

def sample(helper, home, root, pairs, content_digest):
    env = os.environ | {"EBB_HOME": str(home), "EBB_SANDBOX": "1"}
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
    peak = re.search(r"(\d+)\s+maximum resident set size", cli.stderr)
    cpu = re.findall(r"(?m)^(user|sys)\s+([\d.]+)", cli.stderr)
    check(peak is not None and len(cpu) == 2, "process resource data is missing")
    row = {"fullMs": full_ms, "scanCPUSeconds": sum(float(value) for _, value in cpu),
           "scanPeakRSSBytes": int(peak[1]), "walkMs": meta["elapsed"] / 1e6,
           "snapshotBytes": (state / "last.tree").stat().st_size, "scannedBytes": meta["scanned"],
           "files": meta["files"], "dirs": meta["dirs"]}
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
            check(Path(initial["defaultRoot"]).resolve() == home, "helper default root differs from fixture home")
            last_id = initial["last"]["id"]
            def incremental():
                call("/scans", {"root": str(root), "full": False})
                return until(lambda: call("/status"),
                             lambda value: not value["scan"]["running"] and (value["last"]["id"] != last_id or value["scan"].get("error")))
            updated, row["unchangedRefreshMs"] = measure(incremental)
            check(not updated["scan"].get("error"), "refresh failed")
            row["incremental"] = updated["last"].get("incremental", False)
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
            check(all(Path(path).is_file() for path in keepers) and all(not Path(path).exists() for path in extras), "keeper or extra outcome differs")
            _, row["restoreSingleMs"] = measure(lambda: call(f"/ops/{receipt['ops'][0]['id']}/undo", {}))
            for op in receipt["ops"][1:]:
                call(f"/ops/{op['id']}/undo", {})
            for i, digest in enumerate(content_digest):
                for side in ("A", "B"):
                    check(hashlib.sha256((root / f"matches/{side}/project-{i:03}.mov").read_bytes()).hexdigest() == digest, "restored file bytes differ")
            return row
        finally:
            proc.terminate()
            try:
                proc.wait(timeout=8)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=8)

with tempfile.TemporaryDirectory(prefix="ebb-454-load-") as space:
    home = Path(space).resolve() / "home"
    root = home / "SampleDisk"
    for i in range(275):
        folder = root / f"work-{i:03}"
        folder.mkdir(parents=True)
        for j in range(200):
            if args.layout == "folders":
                leaf = folder / f"segment-{j:03}"
                leaf.mkdir()
                path = leaf / "project-note.txt"
            else:
                path = folder / f"project-note-{j:03}.txt"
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
        sample(binary, home, root, count, digests)
    for i in range(args.repetitions):
        for name in (variants if i % 2 == 0 else reversed(variants)):
            row = sample(variants[name], home, root, count, digests)
            print(json.dumps({"sample": i + 1, "variant": name, **row}), flush=True)
            result[name].append(row)
    report = {"configuration": "Local filesystem, warm metadata cache, fresh full-scan process per sample, then scoped helper API.",
              "layout": args.layout,
              "samples": result, "median": {name: {metric: statistics.median(row[metric] for row in rows) for metric in rows[0]} for name, rows in result.items()}}
    args.output.write_text(json.dumps(report, indent=2) + "\n")
