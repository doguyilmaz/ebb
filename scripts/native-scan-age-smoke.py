#!/usr/bin/env python3
"""Verify packaged incremental directory ages in an owned sandbox only."""
import argparse
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time
from urllib.parse import urlencode
from urllib.request import Request, urlopen


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


def run(engine):
    scratch = Path(tempfile.mkdtemp(prefix="ebb-scan-age-smoke-")).resolve()
    home = scratch / "home"
    root = home / "Pictures"
    folder = root / "parent/album"
    folder.mkdir(parents=True)
    file = folder / "newest.bin"
    file.write_bytes(b"owned age fixture" * 131072)
    os.utime(file, (1900000000, 1900000000))
    for directory in [folder, folder.parent]:
        os.utime(directory, (1700000000, 1700000000))
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
    process = None
    try:
        with tempfile.TemporaryFile() as log:
            process = subprocess.Popen([str(engine), "serve", "--port", str(port)],
                env=dict(os.environ, EBB_HOME=str(home), EBB_SANDBOX="1"),
                stdin=subprocess.DEVNULL, stdout=log, stderr=log)
            record = home / ".local/state/ebb/server.json"
            deadline = time.monotonic() + 15
            while time.monotonic() < deadline:
                check(process.poll() is None, "owned helper exited before readiness")
                if record.exists() and json.loads(record.read_text()).get("pid") == process.pid:
                    break
                time.sleep(0.05)
            else:
                raise RuntimeError("owned helper did not publish its record")
            token = (record.parent / "ui-token").read_text().strip()
            base = f"http://127.0.0.1:{port}/api/v1"

            def request(method, route, body=None):
                req = Request(base + route, method=method,
                    data=None if body is None else json.dumps(body).encode(),
                    headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
                with urlopen(req, timeout=10) as response:
                    return json.load(response)

            def settled(watcher=False):
                deadline = time.monotonic() + 30
                while time.monotonic() < deadline:
                    value = request("GET", "/status")
                    check(value.get("sandboxed"), "lost sandbox isolation")
                    check(not value["scan"].get("error"), "owned scan failed")
                    if not value["scan"]["running"] and (not watcher or (value.get("changes") or {}).get("ready")):
                        return value
                    time.sleep(0.05)
                raise RuntimeError("owned scan/watcher did not settle")

            def scan(full):
                request("POST", "/scans", {"root": str(root), "full": full, "gentle": True})
                return settled(watcher=full)

            first = scan(True)
            check(first["last"]["root"] == str(root), "scan escaped the owned fixture")
            file.unlink()
            os.utime(folder, (1800000000, 1800000000))
            updated = scan(False)
            check(updated["last"].get("incremental"), "native incremental delivery was not accepted")
            observed = {}
            for directory in [root, folder.parent, folder]:
                result = request("GET", "/tree?" + urlencode({"path": str(directory), "minShare": 0}))
                observed[str(directory)] = result["root"]["modified"]
                check(observed[str(directory)] == 1800000000, "stale directory age survived the incremental scan")
            fresh = scan(True)
            check(not fresh["last"].get("incremental"), "explicit full scan was not full")
            for directory in observed:
                result = request("GET", "/tree?" + urlencode({"path": directory, "minShare": 0}))
                check(result["root"]["modified"] == observed[directory], "incremental and full ages disagree")
            check(updated["last"]["files"] == fresh["last"]["files"] == 0, "deleted fixture file is still counted")
            print(json.dumps({"incremental": True, "checkedDirectories": len(observed), "modified": 1800000000,
                "fullMatches": True, "sandboxed": True}, sort_keys=True))
    finally:
        if process is not None and process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                pass
        if process is None or process.poll() is not None:
            shutil.rmtree(scratch)
        else:
            print("Owned helper still draining; fixture retained at " + str(scratch))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    engine = parser.parse_args().engine.resolve(strict=True)
    check(engine.is_file() and os.access(engine, os.X_OK), "engine must be executable")
    run(engine)
