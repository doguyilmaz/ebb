#!/usr/bin/env python3
"""Exercise only an owned packaged engine and a disposable, sandboxed home."""

import argparse
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


def free_port():
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        return listener.getsockname()[1]


def request(base, token, method, path, body=None):
    payload = None if body is None else json.dumps(body).encode()
    req = Request(base + path, data=payload, method=method)
    req.add_header("Authorization", "Bearer " + token)
    req.add_header("Content-Type", "application/json")
    try:
        response = urlopen(req, timeout=5)
    except HTTPError as error:
        response = error
    with response:
        raw = response.read()
        return response.status, json.loads(raw) if raw else None


def scan(base, token, home):
    status, _ = request(base, token, "POST", "/scans", {"root": str(home), "full": True})
    check(status == 202, "fixture full scan was not accepted")
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        status, body = request(base, token, "GET", "/status")
        check(status == 200, "fixture status failed")
        if not body["scan"]["running"]:
            check(not body["scan"].get("error"), "fixture scan reported failure")
            check(body.get("last") is not None, "fixture scan has no completed result")
            return body["last"]
        time.sleep(0.05)
    raise RuntimeError("fixture scan timed out")


def run(engine):
    scratch = Path(tempfile.mkdtemp(prefix="ebb-native-handoff-"))
    home = scratch / "home"
    home.mkdir(mode=0o700)
    documents = home / "Documents"
    documents.mkdir()
    keep = documents / "keep.bin"
    keep.write_bytes(b"fixture\n" * 131072)
    original = keep.read_bytes()
    state = home / ".local/state/ebb"
    processes = []
    try:
        for generation in range(2):
            port = free_port()
            env = dict(os.environ, EBB_HOME=str(home), EBB_SANDBOX="1")
            with tempfile.TemporaryFile() as log:
                process = subprocess.Popen(
                    [str(engine), "serve", "--port", str(port)],
                    env=env, stdin=subprocess.DEVNULL, stdout=log, stderr=log,
                )
                processes.append(process)
                deadline = time.monotonic() + 10
                record = state / "server.json"
                while time.monotonic() < deadline:
                    check(process.poll() is None, "owned engine exited during startup")
                    if record.exists():
                        current = json.loads(record.read_text())
                        if current.get("pid") == process.pid and current.get("port") == port:
                            break
                    time.sleep(0.05)
                else:
                    raise RuntimeError("owned engine did not publish its fixture record")
                token = (state / "ui-token").read_text().strip()
                base = f"http://127.0.0.1:{port}/api/v1"
                code, health = request(base, token, "GET", "/health")
                check(code == 200 and "idle-engine-handoff-v1" in health.get("capabilities", []), "packaged handoff capability missing")
                previous = scan(base, token, home)

                if generation == 0:
                    code, reservation = request(base, token, "POST", "/engine/handoff/prepare", {})
                    check(code == 200, "owned engine did not prepare")
                    code, refusal = request(base, token, "POST", "/scans", {"full": True})
                    check(code == 409 and refusal.get("code") == "engine-handoff", "prepared engine admitted a scan")
                    code, status = request(base, token, "GET", "/status")
                    check(code == 200 and status["last"] == previous, "preparation changed the completed result")
                    code, _ = request(base, token, "POST", "/engine/handoff/abort", {"ticket": "wrong"})
                    check(code == 410, "wrong handoff ticket was accepted")
                    code, _ = request(base, token, "POST", "/engine/handoff/abort", {"ticket": reservation["ticket"]})
                    check(code == 204, "valid handoff abort failed")
                    scan(base, token, home)
                    print("ok    packaged prepare, refusal, retained results, abort and full-scan retry")
                    code, reservation = request(base, token, "POST", "/engine/handoff/prepare", {})
                    check(code == 200, "second prepare failed")
                    code, result = request(base, token, "POST", "/engine/handoff/commit", {"ticket": reservation["ticket"]})
                    check(code == 202 and result.get("stopping"), "commit acknowledgement missing")
                    check(process.wait(timeout=10) == 0, "owned engine did not exit normally after commit")
                    check(not record.exists(), "committed engine retained its discovery record")
                    print("ok    packaged commit response, normal process exit and discovery cleanup")
                else:
                    code, plan = request(base, token, "POST", "/plans", {"paths": [str(keep)], "source": "ui"})
                    check(code == 200, "fixture native review was not created")
                    code, refusal = request(base, token, "POST", "/engine/handoff/prepare", {})
                    check(code == 409 and refusal.get("code") == "pending-reviews", "handoff discarded a pending native review")
                    code, retained = request(base, token, "GET", "/plans/" + plan["id"])
                    check(code == 200 and retained["id"] == plan["id"], "pending review was not retained")
                    process.terminate()
                    check(process.wait(timeout=10) == 0, "fixture engine did not stop normally")
                    print("ok    replacement process can scan; pending native review blocks handoff")
                check(keep.read_bytes() == original, "handoff changed fixture content")
        print("all packaged engine handoff checks passed")
    finally:
        for process in processes:
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    pass
        if all(process.poll() is not None for process in processes):
            shutil.rmtree(scratch)
        else:
            print("Owned engine is still draining; generated fixture retained at " + str(scratch))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    args = parser.parse_args()
    engine = args.engine.resolve(strict=True)
    check(engine.is_file() and os.access(engine, os.X_OK), "engine must be executable")
    run(engine)
