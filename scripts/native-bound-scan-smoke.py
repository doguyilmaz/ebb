#!/usr/bin/env python3
"""Verify bound selection/scanning using a packaged helper and an owned sandbox."""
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
from urllib.parse import quote
from urllib.request import Request, urlopen


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


def request(base, token, method, path, body=None):
    req = Request(base + path, data=None if body is None else json.dumps(body).encode(), method=method)
    req.add_header("Authorization", "Bearer " + token)
    req.add_header("Content-Type", "application/json")
    try:
        response = urlopen(req, timeout=10)
    except HTTPError as error:
        response = error
    with response:
        raw = response.read()
        return response.status, json.loads(raw) if raw else None


def settled(base, token):
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        code, value = request(base, token, "GET", "/status")
        check(code == 200 and value.get("sandboxed"), "lost sandbox connection")
        if not value["scan"]["running"]:
            return value
        time.sleep(0.05)
    raise RuntimeError("owned scan did not settle")


def verify_review(base, token, scan, finding, file, generated, original, generated_bytes):
    path, suggestion = str(file), str(generated.parent)
    code, details = request(base, token, "GET", "/explain?path=" + quote(path))
    check(code == 200 and details["item"]["path"] == path, "file details returned a different path")
    draft = {"paths": [path], "pathScanId": scan["id"], "findingIds": [finding["id"]],
             "findingScanId": scan["id"], "source": "ui"}
    code, plan = request(base, token, "POST", "/plans", draft)
    check(code == 200 and plan["needsApproval"] and not plan["approved"], "review lacks an explicit approval boundary")
    items = {item["path"]: item for item in plan["items"]}
    check(len(plan["items"]) == 2 and set(items) == {path, suggestion}, "review targets differ from the mixed draft")
    check(items[path]["action"]["kind"] == "trash" and not items[path].get("blocked"), "file does not have the proposed Trash action")
    check(items[suggestion]["action"]["kind"] == "delete" and not items[suggestion].get("blocked") and
          items[suggestion]["findingId"] == finding["id"], "suggestion lost its proposed action or identity")
    check(plan.get("scanLocation") == {"path": scan["root"], "identity": scan["rootIdentity"]}, "review lost the bound location")
    code, reviews = request(base, token, "GET", "/reviews")
    check(code == 200 and [review["plan"]["id"] for review in reviews["reviews"]] == [plan["id"]], "the single draft is missing from the queue")
    code, _ = request(base, token, "POST", f"/plans/{plan['id']}/discard")
    check(code == 204, "review was not discarded")
    for endpoint, field in [("/reviews", "reviews"), ("/ops", "ops")]:
        code, result = request(base, token, "GET", endpoint)
        check(code == 200 and field in result and not result[field], f"discard left records in {field}")
    check(file.read_bytes() == original and generated.read_bytes() == generated_bytes and settled(base, token)["last"] == scan,
          "review changed the owned file or saved scan")
    print("ok    exact file details, mixed Trash and permanent review, and byte-for-byte preservation after discard")


def run(engine, check_duplicates=False, check_review=False, check_volumes=False):
    scratch = Path(tempfile.mkdtemp(prefix="ebb-bound-scan-smoke-")).resolve()
    home = scratch / "home"
    folder = home / "Documents"
    folder.mkdir(parents=True, mode=0o700)
    original = b"owned bound scan fixture\n" * 65536
    (folder / "keep.bin").write_bytes(original)
    if check_duplicates:
        (folder / "second.bin").write_bytes(original)
    volume_mount = home / "QA mounted disk"
    alias = scratch / "home-alias"
    alias.symlink_to(home, target_is_directory=True)
    rule_dir = home / ".config/ebb/rules"
    rule_dir.mkdir(parents=True)
    rule_target = folder
    action = ""
    if check_review:
        generated = folder / "Generated Previews" / "Report.tmp"
        generated.parent.mkdir()
        generated_bytes = b"owned generated report preview\n" * 65536
        generated.write_bytes(generated_bytes)
        rule_target = generated.parent
        action = 'action = { kind = "delete" }'
    (rule_dir / "owned-fixture.toml").write_text(f'''[[rule]]
id = "qa.bound-home"
title = "Owned fixture"
category = "package-cache"
safety = "caution"
paths = ["~/{rule_target.relative_to(home)}"]
min_size = "1MiB"
min_target = "1MiB"
{action}
''')
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
    process = None
    try:
        with tempfile.TemporaryFile() as log:
            process = subprocess.Popen([str(engine), "serve", "--port", str(port)], env=dict(os.environ, EBB_HOME=str(alias), EBB_SANDBOX="1"), stdin=subprocess.DEVNULL, stdout=log, stderr=log)
            state = home / ".local/state/ebb"
            deadline = time.monotonic() + 10
            while time.monotonic() < deadline:
                check(process.poll() is None, "owned helper exited during startup")
                record = state / "server.json"
                if record.exists():
                    value = json.loads(record.read_text())
                    if value.get("pid") == process.pid and value.get("port") == port:
                        break
                time.sleep(0.05)
            else:
                raise RuntimeError("owned helper did not publish its record")
            token = (state / "ui-token").read_text().strip()
            base = f"http://127.0.0.1:{port}/api/v1"
            code, health = request(base, token, "GET", "/health")
            check(code == 200 and "bound-scan-root-v1" in health.get("capabilities", []), "packaged capability missing")
            initial = settled(base, token)
            check(Path(initial["defaultRoot"]).resolve() == home, "helper default root is not the owned fixture")
            code, selection = request(base, token, "POST", "/storage/selection", {"path": str(folder)})
            check(code == 200 and selection.get("path") == str(folder), "selection capture failed")
            identity = selection["identity"]
            parts = identity.split(":")
            check(len(parts) == 5 and parts[0] == "mac1", "native volume identity missing")
            observed = ":".join(parts[1:3])
            check(selection.get("objectIdentity") == observed, "capture did not report its observed object")
            for expected, wanted in [(observed, 200), ("changed-object", 409)]:
                code, _ = request(base, token, "POST", "/storage/selection", {"path": str(folder), "expectedObjectIdentity": expected})
                check(code == wanted, "catalog observation was not enforced")
            check(not settled(base, token).get("last"), "metadata capture unexpectedly scanned")
            previous = None
            for _ in range(2):
                code, _ = request(base, token, "POST", "/storage/scans", {"root": str(folder), "expectedRootIdentity": identity, "full": False})
                check(code == 202, "bound scan admission failed")
                status = settled(base, token)
                check(not status["scan"].get("error"), "bound scan failed")
                last = status.get("last")
                check(last and last.get("rootIdentity") == identity and last.get("root") == str(folder), "saved result lost selected identity")
                if previous is None or "bound-scan-update-v1" not in health.get("capabilities", []):
                    check(not last.get("incremental"), "no trusted baseline for a bound incremental scan")
                code, found = request(base, token, "GET", "/findings")
                matches = [item for item in found.get("findings", []) if item.get("ruleId") == "qa.bound-home"]
                check(code == 200 and len(matches) == 1, "canonical bound scan lost the aliased home's finding")
                check([item["path"] for item in matches[0]["targets"]] == [str(rule_target)], "finding target did not retain scanned path")
                if previous:
                    check(last["id"] != previous["id"], "rescan reused old result")
                previous = last
            print("ok    packaged capture, catalog observation, bound scan/rescan and saved identity")
            print("ok    home-relative findings retained through canonical bound scan and rescan")
            if check_review:
                verify_review(base, token, previous, matches[0], folder / "keep.bin", generated, original, generated_bytes)
            if check_duplicates:
                duplicate_query = {"path": str(folder), "minSize": 1 << 20}
                code, _ = request(base, token, "POST", "/duplicates", duplicate_query)
                check(code == 202, "bound duplicate search admission failed")
                deadline = time.monotonic() + 15
                while time.monotonic() < deadline:
                    code, duplicates = request(base, token, "GET", "/duplicates")
                    check(code == 200, "duplicate search state unavailable")
                    if not duplicates["running"]:
                        break
                    time.sleep(0.05)
                else:
                    raise RuntimeError("owned duplicate search did not settle")
                groups = (duplicates.get("result") or {}).get("groups", [])
                check(len(groups) == 1 and {copy["path"] for copy in groups[0]["copies"]} ==
                      {str(folder / name) for name in ("keep.bin", "second.bin")}, "bound search returned the wrong paths")
            moved = home / "Documents.original"
            folder.rename(moved)
            probe = {"path": str(folder), "expectedRootIdentity": identity}
            code, unavailable = request(base, token, "POST", "/storage/selection", probe)
            check(code == 409 and unavailable.get("code") == "scan-location-unavailable", "missing saved folder reported as available")
            moved.rename(folder)
            code, returned = request(base, token, "POST", "/storage/selection", probe)
            check(code == 200 and returned.get("identity") == identity, "same folder failed the saved identity check on return")
            check(settled(base, token).get("last") == previous, "connection check changed the saved scan")
            print("ok    missing folder and matching return distinguished without rescanning")

            folder.rename(moved)
            folder.mkdir()
            replacement = b"replacement must not become the selected result"
            (folder / "replacement.bin").write_bytes(replacement)
            code, changed = request(base, token, "POST", "/storage/selection", probe)
            check(code == 409 and changed.get("code") == "scan-location-changed", "connection check accepted the replacement")
            code, _ = request(base, token, "POST", "/storage/scans", {"root": str(folder), "expectedRootIdentity": identity, "full": False})
            check(code == 202, "stale selection admission failed unexpectedly")
            rejected = settled(base, token)
            check("selected scan location changed" in rejected["scan"].get("error", ""), "replacement not rejected")
            check(rejected["scan"].get("errorCode") == "scan-location-changed" and rejected["scan"].get("root") == str(folder), "scan failure has no actionable location")
            check(rejected.get("last") == previous, "failed scan replaced saved results")
            check((moved / "keep.bin").read_bytes() == original and (folder / "replacement.bin").read_bytes() == replacement, "fixture contents changed")
            print("ok    replacement refused, previous result and both trees preserved")
            if check_duplicates:
                code, refused = request(base, token, "POST", "/duplicates", duplicate_query)
                check(code == 409 and refused.get("code") == "scan-location-changed", "duplicate search accepted the replacement")
                code, retained = request(base, token, "GET", "/duplicates")
                check(code == 200 and not retained["running"] and retained.get("result") == duplicates["result"],
                      "duplicate rejection replaced the saved matches")
                check((moved / "second.bin").read_bytes() == original, "the second original was modified")
                print("ok    bound duplicate search, typed replacement refusal and retained matches")

            code, selection = request(base, token, "POST", "/storage/selection", {"path": str(folder)})
            check(code == 200 and selection.get("path") == str(folder) and selection["identity"] != identity, "fresh selection did not identify the current folder")
            code, _ = request(base, token, "POST", "/storage/scans", {"root": str(folder), "expectedRootIdentity": selection["identity"], "full": True})
            check(code == 202, "new selection was not accepted")
            recovered = settled(base, token)
            check(not recovered["scan"].get("errorCode") and not recovered["scan"].get("error"), "old scan failure survived a successful scan")
            check(recovered["last"]["id"] != previous["id"] and recovered["last"]["rootIdentity"] == selection["identity"], "newly chosen folder was not published")
            check((moved / "keep.bin").read_bytes() == original and (folder / "replacement.bin").read_bytes() == replacement, "recovery changed fixture contents")
            print("ok    explicit fresh selection recovered and cleared the earlier error")
            if check_volumes:
                from qa.native_volume_reconnect import check_reconnect
                check_reconnect(scratch, volume_mount,
                                lambda method, route, body: request(base, token, method, route, body),
                                lambda: settled(base, token))
                print("ok    APFS eject, replacement at the same path, stale approval and read-only review")
    finally:
        if process is not None and process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                pass
        if check_volumes and os.path.ismount(volume_mount):
            print("Still mounted; retaining the fixture at " + str(scratch))
        elif process is None or process.poll() is not None:
            shutil.rmtree(scratch)
        else:
            print("Owned helper is still draining; fixture retained at " + str(scratch))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("--check-duplicates", action="store_true")
    parser.add_argument("--check-review", action="store_true")
    parser.add_argument("--check-volumes", action="store_true", help="mount and eject two temporary APFS disk images")
    args = parser.parse_args()
    engine = args.engine.resolve(strict=True)
    check(engine.is_file() and os.access(engine, os.X_OK), "engine must be executable")
    run(engine, check_duplicates=args.check_duplicates, check_review=args.check_review, check_volumes=args.check_volumes)
