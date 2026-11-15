#!/usr/bin/env python3
"""Check an exact helper's local metadata observation API in a disposable home."""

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
import urllib.error
import urllib.request
import uuid


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def request(base, token, method, route, body=None):
    headers = {"Authorization": "Bearer " + token, "Content-Type": "application/json"}
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(base + route, data=data, method=method, headers=headers)
    try:
        response = urllib.request.build_opener(NoRedirect).open(req, timeout=5)
    except urllib.error.HTTPError as error:
        response = error
    with response:
        raw = response.read(1 << 20)
        return response.status, json.loads(raw) if raw else None


def run(engine):
    engine = engine.resolve(strict=True)
    check(engine.is_file() and os.access(engine, os.X_OK), "helper must be an executable file")
    root = Path(tempfile.mkdtemp(prefix="ebb-app-presence-probe-")).resolve()
    identity = root.stat()
    process = None
    safe_to_remove = True
    result = {"helper": str(engine), "helperSHA256": hashlib.sha256(engine.read_bytes()).hexdigest(), "checks": []}
    try:
        home, temporary, outside = root / "home", root / "tmp", root / "outside-checked-locations"
        for directory in [home, temporary, outside]:
            directory.mkdir(mode=0o700)
        app = home / "Applications" / "Studio.app"
        info = plistlib.dumps({"CFBundleIdentifier": "org.example.ebbPresenceFixture", "CFBundleName": "Presence Studio", "CFBundleShortVersionString": "1.0.0"})

        def make_app():
            (app / "Contents").mkdir(parents=True, mode=0o700)
            (app / "Contents" / "Info.plist").write_bytes(info)

        make_app()
        data = home / "Library" / "Preferences" / "org.example.ebbPresenceFixture.plist"
        data.parent.mkdir(parents=True, mode=0o700)
        expected = b"owned app data stays untouched" * 32
        data.write_bytes(expected)
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            port = listener.getsockname()[1]
        environment = {"PATH": "/usr/bin:/bin", "TMPDIR": str(temporary), "EBB_HOME": str(home), "EBB_SANDBOX": "1"}
        with tempfile.TemporaryFile() as log:
            safe_to_remove = False
            process = subprocess.Popen([str(engine), "serve", "--port", str(port)], env=environment, cwd=root, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
            state_root = home / ".local" / "state" / "ebb"
            discovery = state_root / "server.json"
            deadline = time.monotonic() + 15
            record = None
            while time.monotonic() < deadline:
                check(process.poll() is None, "owned helper exited before startup")
                try:
                    record = json.loads(discovery.read_text())
                    if record.get("pid") == process.pid and record.get("port") == port and (state_root / "ui-token").is_file():
                        break
                except (FileNotFoundError, json.JSONDecodeError):
                    pass
                time.sleep(0.05)
            check(record and record.get("pid") == process.pid and record.get("port") == port, "owned helper discovery did not become ready")
            base, token = "http://127.0.0.1:" + str(port) + "/api/v1", (state_root / "ui-token").read_text().strip()
            code, health = request(base, token, "GET", "/health")
            check(code == 200, "owned helper health unavailable")
            result["helperVersion"] = health.get("version")
            identifier = uuid.uuid4().hex
            code, state = request(base, token, "POST", "/apps/presence", {"id": identifier})
            check(code == 200 and state.get("state") == "watching" and state.get("checked") and state.get("candidates") == [], "initial owned presence did not settle")
            route = "/apps/presence/" + identifier
            result["checks"].append("explicit local session without a global disk scan")

            app.rename(outside / "original.app")
            code, state = request(base, token, "POST", route + "/refresh")
            check(code == 200 and len(state.get("candidates", [])) == 1, "scoped absence not recorded")
            candidate = state["candidates"][0]
            check(candidate["state"] == "missing" and candidate["application"]["path"] == str(app) and "elsewhere" in candidate["reason"], "observation overstates scoped absence")
            first_id = candidate["id"]
            code, state = request(base, token, "POST", route + "/refresh")
            check(code == 200 and state["candidates"][0]["id"] == first_id, "quiet refresh discarded pending record")
            result["checks"].append("pending record survives repeated scoped reads with an honest move-elsewhere label")

            broken = app.parent / "Broken.app"
            broken.mkdir(mode=0o700)
            code, state = request(base, token, "POST", route + "/refresh")
            check(code == 200 and state["state"] == "needs-refresh" and state["candidates"][0]["id"] == first_id and state.get("issues"), "partial read discarded or advanced trusted history")
            broken.rmdir()
            code, _ = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": first_id, "appPaths": [str(data)]})
            check(code == 410 and data.read_bytes() == expected, "presence handle became cleanup authority")
            result["checks"].append("partial catalogue retains record; observation handle cannot create a cleanup plan")

            make_app()  # same path/version, new inode; original stays retained outside
            code, state = request(base, token, "POST", route + "/refresh")
            check(code == 200 and state["state"] == "watching" and state["candidates"] == [], "same-version reinstall retained a disappearance")
            app.rename(outside / "reinstalled.app")
            code, state = request(base, token, "POST", route + "/refresh")
            check(code == 200 and len(state["candidates"]) == 1 and state["candidates"][0]["id"] != first_id, "new disappearance reused a retired record")
            candidate_id = state["candidates"][0]["id"]
            code, state = request(base, token, "POST", route + "/keepalive")
            check(code == 200 and state["candidates"][0]["id"] == candidate_id, "keepalive discarded pending record")
            code, state = request(base, token, "DELETE", route + "/candidates/" + candidate_id)
            check(code == 200 and state["candidates"] == [], "dismiss did not retire the record")
            code, state = request(base, token, "POST", route + "/refresh")
            check(code == 200 and state["candidates"] == [], "dismissal resurrected on an unchanged read")
            result["checks"].append("same-version reinstall resolves history; a later disappearance gets a new handle; dismissal stays dismissed")

            code, _ = request(base, token, "DELETE", route)
            check(code == 204, "stop did not complete")
            code, _ = request(base, token, "GET", route)
            check(code == 410, "stopped session remained reachable")
            code, _ = request(base, token, "POST", "/apps/presence", {"id": identifier})
            check(code == 410, "late start escaped cancellation")
            code, status = request(base, token, "GET", "/status")
            check(code == 200 and status.get("last") is None and data.read_bytes() == expected, "observation changed app data or global scan")
            result["checks"].append("stop retires session and late starts; exact app data retained and global scan stays absent")
            result["globalScanCreated"] = False
            result["appDataUnchanged"] = True
    finally:
        if process is not None:
            if process.poll() is None:
                process.terminate()
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=5)
            safe_to_remove = process.poll() is not None
        if safe_to_remove:
            current = root.lstat()
            check(root.resolve() == root and (current.st_dev, current.st_ino, current.st_uid) == (identity.st_dev, identity.st_ino, identity.st_uid), "owned fixture root changed")
            shutil.rmtree(root)
            result["fixtureRemovedAfterOwnerExit"] = True
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("helper", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    evidence = run(args.helper)
    if args.output:
        args.output.write_text(json.dumps(evidence, indent=2) + "\n")
    print(json.dumps(evidence, indent=2))
