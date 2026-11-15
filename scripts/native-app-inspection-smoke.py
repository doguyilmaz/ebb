#!/usr/bin/env python3
"""Check a packaged helper against an exclusively owned, sandboxed app fixture."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import shutil
import socket
import subprocess
import tempfile
import time
import uuid
from urllib.error import HTTPError
from urllib.request import Request, urlopen


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


def request(base, token, method, path, body=None):
    data = None if body is None else json.dumps(body).encode()
    req = Request(base + path, data=data, method=method)
    req.add_header("Authorization", "Bearer " + token)
    req.add_header("Content-Type", "application/json")
    try:
        response = urlopen(req, timeout=30)
    except HTTPError as error:
        response = error
    with response:
        raw = response.read()
        return response.status, json.loads(raw) if raw else None


def run(engine, output):
    scratch = Path(tempfile.mkdtemp(prefix="ebb-native-app-inspection-"))
    identity = scratch.stat()
    home = scratch / "home"
    home.mkdir(mode=0o700)
    temporary = scratch / "tmp"
    temporary.mkdir(mode=0o700)
    app = home / "Applications" / "Ebb Inspection Fixture.app"
    contents = app / "Contents"
    contents.mkdir(parents=True, mode=0o700)
    (contents / "Info.plist").write_bytes(plistlib.dumps({
        "CFBundleIdentifier": "com.example.ebbInspectionFixture",
        "CFBundleName": "Ebb Inspection Fixture",
        "CFBundleShortVersionString": "1.2.3",
        "CFBundleExecutable": "Fixture",
    }))
    payload = contents / "payload.bin"
    payload.write_bytes(b"owned bundle fixture" * 1024)
    preferences = home / "Library" / "Preferences" / "com.example.ebbInspectionFixture.plist"
    preferences.parent.mkdir(parents=True, mode=0o700)
    preferences.write_bytes(b"owned preferences")
    cache = home / "Library" / "Caches" / "com.example.ebbInspectionFixture"
    cache.mkdir(parents=True, mode=0o700)
    cached_file = cache / "cache.bin"
    cached_file.write_bytes(b"owned cache" * 1024)
    expected = {path: path.read_bytes() for path in [payload, preferences, cached_file]}
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
    environment = {"PATH": "/usr/bin:/bin", "TMPDIR": str(temporary), "EBB_HOME": str(home), "EBB_SANDBOX": "1"}
    process = None
    result = {"helper": str(engine), "helperSHA256": hashlib.sha256(engine.read_bytes()).hexdigest(), "checks": [], "globalScanCreated": False}
    try:
        with tempfile.TemporaryFile() as log:
            process = subprocess.Popen([str(engine), "serve", "--port", str(port)], env=environment, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
            state = home / ".local" / "state" / "ebb"
            deadline = time.monotonic() + 15
            while time.monotonic() < deadline:
                check(process.poll() is None, "owned fixture helper exited during startup")
                record = state / "server.json"
                if record.exists():
                    current = json.loads(record.read_text())
                    if current.get("pid") == process.pid and current.get("port") == port:
                        break
                time.sleep(0.025)
            else:
                raise RuntimeError("owned helper did not publish its own discovery record")
            token = (state / "ui-token").read_text().strip()
            base = f"http://127.0.0.1:{port}/api/v1"
            code, health = request(base, token, "GET", "/health")
            check(code == 200 and "direct-app-inspection-v1" in health.get("capabilities", []), "packaged direct inspection capability missing")
            result["version"] = health.get("version")
            code, catalogue = request(base, token, "POST", "/apps/catalogue", {})
            check(code == 200 and any(item["path"] == str(app) for item in catalogue["apps"]), "owned app absent from live catalogue")
            check(all("bytes" not in item and "alloc" not in item for item in catalogue["apps"]), "live catalogue invented size measurements")
            result["checks"].append("live catalogue without a disk scan")

            def inspect():
                identifier = uuid.uuid4().hex
                code, _ = request(base, token, "POST", "/apps/inspections", {"id": identifier, "path": str(app)})
                check(code == 202, "owned application check was not accepted")
                code, checked = request(base, token, "GET", "/apps/inspections/" + identifier + "?wait=1")
                check(code == 200 and checked.get("state") == "ready", "owned application check did not become ready")
                locations = checked["report"]["locations"]
                measured = {item["path"] for item in locations if item["state"] == "measured" and "bytes" in item and "alloc" in item and not item.get("reason") and not item.get("shared") and not item.get("uncertain")}
                check({str(app), str(preferences), str(cache)} <= measured, "fixture related locations were not eligible measurements")
                return identifier

            def review(identifier, paths):
                code, plan = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier, "appPaths": [str(path) for path in paths], "source": "native-app-smoke"})
                check(code == 200 and plan["needsApproval"], "owned private review was not created with explicit approval")
                check(all(not item.get("blocked") for item in plan["items"]), "owned private review contains a blocked item")
                code, _ = request(base, token, "POST", "/plans/" + plan["id"] + "/approve")
                check(code == 200, "owned private review could not be approved")
                return plan

            def execute(plan, count):
                code, receipt = request(base, token, "POST", "/plans/" + plan["id"] + "/execute")
                check(code == 200 and receipt["done"] == count and receipt["failed"] == 0 and receipt["refused"] == 0, "owned operation did not complete with exact receipts")
                check(len(receipt["ops"]) == count and all(op.get("trashUrl") for op in receipt["ops"]), "owned operation has no restorable Trash receipts")
                return receipt

            identifier = inspect()
            stale = review(identifier, [preferences])
            preferences.write_bytes(b"changed after the review")
            code, changed = request(base, token, "POST", "/plans/" + stale["id"] + "/execute")
            check(code == 409 and changed.get("code") == "app-inspection-changed", "changed owned data was not refused")
            check(app.exists() and preferences.exists(), "refused review changed fixture paths")
            code, _ = request(base, token, "POST", "/plans/" + stale["id"] + "/discard")
            check(code == 204, "stale fixture review was not discarded")
            preferences.write_bytes(expected[preferences])
            result["checks"].append("changed reviewed data refused without removal")
            reset = execute(review(inspect(), [preferences]), 1)
            check(app.exists() and not preferences.exists(), "owned reset did not keep its application")
            code, _ = request(base, token, "POST", "/ops/" + reset["ops"][0]["id"] + "/undo")
            check(code == 204 and preferences.read_bytes() == expected[preferences], "owned reset receipt could not restore exact data")
            result["checks"].append("data-only reset and exact undo")
            removal = execute(review(inspect(), [app, preferences, cache]), 3)
            check(not app.exists() and not preferences.exists() and not cache.exists(), "owned app removal left a selected path behind")
            for operation in reversed(removal["ops"]):
                code, _ = request(base, token, "POST", "/ops/" + operation["id"] + "/undo")
                check(code == 204, "owned app operation could not be restored")
            check(all(path.read_bytes() == data for path, data in expected.items()), "restored owned content differs")
            result["checks"].append("app and related files removed to owned Trash and restored")
            code, status = request(base, token, "GET", "/status")
            check(code == 200 and status.get("last") is None and not status["scan"]["running"], "app operations created a global disk scan")
            result["checks"].append("global disk scan remains absent")
            process.terminate()
            check(process.wait(timeout=15) == 0, "owned helper did not stop normally")
    finally:
        if process is not None and process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=15)
            except subprocess.TimeoutExpired:
                pass
        if process is None or process.poll() is not None:
            current = scratch.lstat()
            check((current.st_dev, current.st_ino, current.st_uid) == (identity.st_dev, identity.st_ino, os.getuid()) and not scratch.is_symlink(), "owned fixture directory identity changed")
            shutil.rmtree(scratch)
            result["fixtureRemovedAfterOwnerExit"] = True
        else:
            print("Owned helper is still draining; retained fixture at " + str(scratch))
    if output:
        output.write_text(json.dumps(result, indent=2) + "\n")
    print("all packaged app inspection, review, reset, removal and undo checks passed")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("--output", type=Path)
    arguments = parser.parse_args()
    engine = arguments.engine.resolve(strict=True)
    check(engine.is_file() and os.access(engine, os.X_OK), "engine must be an executable file")
    run(engine, arguments.output)
