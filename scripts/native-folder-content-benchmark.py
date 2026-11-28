#!/usr/bin/env python3
"""Compare private exact-folder searches using two packaged macOS helpers."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import socket
import statistics
import subprocess
import tempfile
import time
import urllib.request
import uuid

from qa.native_process_counters import delta, load_sampler


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


def measure(scratch, helpers, repetitions):
    home = scratch / "owned-home"
    temp = scratch / "runtime-tmp"
    source = home / "Document archive"
    for path in (temp, source):
        path.mkdir(parents=True, mode=0o700)
    state = home / ".local/state/ebb"
    server_record = state / "server.json"
    sampler = load_sampler(scratch)

    data = bytearray(bytes(range(256)) * 4096)
    same_digest = hashlib.sha256(data).hexdigest()
    def put(path, payload):
        with path.open("xb") as stream:
            stream.write(payload)
    exact_paths = set()
    for index in range(192):
        path = source / f"Clip {index:03}.mov"
        if index < 48:
            exact_paths.add(str(path))
        elif index < 64:
            data[len(data) // 2] = index + 1
        else:
            data[0] = index
        put(path, data)
    for i in range(2048):
        put(source / f"Note {i:04}.txt", f"owned note {i}\n".encode())
    small = [(source / f"Small {letter}.txt") for letter in ("A", "B", "C")]
    for index, path in enumerate(small):
        put(path, (b"d" if index == 2 else b"r") * (48 << 10))
    def inventory_fingerprint():
        results = {}
        for path in sorted(source.iterdir()):
            with path.open("rb") as stream:
                info = os.fstat(stream.fileno())
                results[path.name] = (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns,
                                      hashlib.file_digest(stream, "sha256").hexdigest())
        return results
    fingerprint = inventory_fingerprint()

    def port_number():
        with socket.socket() as s:
            s.bind(("127.0.0.1", 0))
            return s.getsockname()[1]

    def run(label):
        check(not server_record.exists(), "a helper already owns the fixture")
        helper = helpers[label]
        port = port_number()
        env = {"PATH": "/usr/bin:/bin", "TMPDIR": str(temp), "EBB_HOME": str(home), "EBB_SANDBOX": "1",
               "GOMAXPROCS": "4", "LC_ALL": "C"}
        with tempfile.TemporaryFile(dir=temp) as output:
            proc = subprocess.Popen([helper, "serve", "--port", str(port)], env=env, cwd=scratch,
                                    stdin=subprocess.DEVNULL, stdout=output, stderr=output)
            try:
                deadline = time.monotonic() + 5
                while time.monotonic() < deadline:
                    check(proc.poll() is None, "owned helper exited before listening")
                    if server_record.exists():
                        record = json.loads(server_record.read_text())
                        if (record["pid"], record["port"], record["daemon"]) == (proc.pid, port, False):
                            break
                    time.sleep(0.02)
                else:
                    raise RuntimeError("owned helper did not report its address")
                token = (state / "ui-token").read_text().strip()
                def api(path, data=None):
                    headers = {"Authorization": "Bearer " + token, "Content-Type": "application/json"}
                    url = f"http://127.0.0.1:{port}/api/v1{path}"
                    request = urllib.request.Request(url, headers=headers, data=None if data is None else json.dumps(data).encode())
                    with urllib.request.urlopen(request, timeout=15) as response:
                        return json.load(response)
                status = api("/status")
                check(status["sandboxed"] and Path(status["defaultRoot"]) == home and not status.get("last"),
                      "helper scope differs from the unscanned fixture")
                def search(ref=None):
                    identifier = uuid.uuid4().hex
                    params = {"id": identifier, "path": str(source), "minSize": 1 << 20}
                    if ref:
                        params["referencePath"] = str(ref)
                    accepted = api("/duplicates/folders", params)
                    check(accepted["id"] == identifier, "helper returned a different search ID")
                    checked = api(f"/duplicates/folders/{identifier}?wait=1")
                    check(checked["state"] == "ready", checked.get("error") or "folder search did not finish")
                    return checked

                first = sampler(proc.pid)
                tick = time.perf_counter_ns()
                checked = search()
                elapsed_ns = time.perf_counter_ns() - tick
                last = sampler(proc.pid)
                report = checked["result"]
                folder = checked["inventory"]
                check(folder["files"] == len(fingerprint) and folder["problems"] == 0, "fixture inventory is incomplete")
                check(report.get("skipped", 0) == 0 and report["verification"] == "owned-folder-v1",
                      "the report did not verify all candidates")
                check(report["hashed"] == 64 and len(report["groups"]) == 1, "the exact match count changed")
                group = report["groups"][0]
                check(group["hash"] == same_digest and {copy["path"] for copy in group["copies"]} == exact_paths,
                      "matching paths or full SHA-256 differ from the fixture")
                for copy in group["copies"]:
                    stat = Path(copy["path"]).stat()
                    stamp = copy["stamp"]
                    proof = (stamp["dev"], stamp["ino"], stamp["size"], stamp["modified"], stamp["changed"], stamp["mode"], stamp["links"])
                    live = (stat.st_dev, stat.st_ino, stat.st_size, stat.st_mtime_ns, stat.st_ctime_ns, stat.st_mode & 0o777, stat.st_nlink)
                    check(proof == live, "a returned match does not describe the current file")

                small_result = search(small[0])["result"]
                check(len(small_result["groups"]) == 1 and small_result["referencePath"] == str(small[0]),
                      "the reference search changed scope")
                small_group = small_result["groups"][0]
                check([copy["path"] for copy in small_group["copies"]] == [str(p) for p in small[:2]],
                      "the small reference or its copy is missing")
                check(small_group["hash"] == hashlib.sha256(b"r" * (48 << 10)).hexdigest(),
                      "the small reference has a different hash")
                check(not (state / "last.json").exists() and not (state / "last.tree").exists(),
                      "the folder search wrote a disk scan")
                observation = {"api_ns": elapsed_ns, "inventory_ns": folder["elapsed"], "content_ns": report["elapsed"],
                               **delta(first, last), "rss_before": first["rss"], "rss_after": last["rss"],
                               "footprint_before": first["footprint"], "footprint_after": last["footprint"],
                               "lifetime_peak_footprint": last["peak_footprint"]}
            finally:
                if proc.poll() is None:
                    proc.terminate()
                try:
                    proc.wait(timeout=7)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait(timeout=3)
                check(proc.returncode == 0, f"owned helper did not stop normally ({proc.returncode})")
                check(not server_record.exists(), "owned helper left its discovery record")
        return observation

    warmup = {label: run(label) for label in helpers}
    records = []
    for index in range(repetitions):
        order = ("before", "after") if index % 2 == 0 else ("after", "before")
        records.append({"order": list(order), **{label: run(label) for label in order}})
        print(f"{index + 1}/{repetitions} helper pairs", flush=True)
    check(inventory_fingerprint() == fingerprint, "fixture files changed during the benchmark")
    metrics = {
        metric: {label: {
            "median": statistics.median(pair[label][metric] for pair in records),
            "min": min(pair[label][metric] for pair in records),
            "max": max(pair[label][metric] for pair in records),
        } for label in helpers} for metric in warmup["before"]
    }
    document = {"warmup": warmup, "records": records, "summary": metrics,
                "fixture": {"files": len(fingerprint), "bytes": sum(info[2] for info in fingerprint.values()),
                            "fullHashes": 64, "matches": 48, "sameSampleUnequal": 16, "smallReferenceFiles": 2},
                "fileFingerprintsUnchanged": True, "helperExitVerified": True}
    document["helpers"] = {label: hashlib.sha256(path.read_bytes()).hexdigest() for label, path in helpers.items()}
    return document


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--repetitions", type=int, default=7)
    args = parser.parse_args()
    if args.repetitions < 3:
        parser.error("use at least three paired repetitions")
    if args.output.exists() or args.output.is_symlink():
        parser.error("choose a new output file")
    helpers = {label: path.resolve(strict=True) for label, path in (("before", args.before), ("after", args.after))}
    for helper in helpers.values():
        if not helper.is_file() or not os.access(helper, os.X_OK):
            parser.error(f"not an executable helper: {helper}")
    with tempfile.TemporaryDirectory(prefix="ebb-folder-content-", dir="/private/tmp") as temporary:
        document = measure(Path(temporary), helpers, args.repetitions)
    with args.output.open("x") as output:
        output.write(json.dumps(document, indent=2) + "\n")
    for name in ("api_ns", "inventory_ns", "content_ns", "cpu_ns", "lifetime_peak_footprint", "read_bytes"):
        values = document["summary"][name]
        print(name, values["before"]["median"], values["after"]["median"])


if __name__ == "__main__":
    main()
