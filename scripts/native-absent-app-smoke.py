#!/usr/bin/env python3
"""Verify an exact helper's absent-app review in one exclusively owned home."""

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
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(base + route, data=data, method=method,
                                 headers={"Authorization": "Bearer " + token,
                                          "Content-Type": "application/json"})
    try:
        response = urllib.request.build_opener(NoRedirect).open(req, timeout=30)
    except urllib.error.HTTPError as error:
        response = error
    with response:
        raw = response.read((1 << 20) + 1)
        check(len(raw) <= 1 << 20, "owned response exceeded its bound")
        return response.status, json.loads(raw) if raw else None


def run(engine):
    engine = engine.resolve(strict=True)
    check(engine.is_file() and os.access(engine, os.X_OK), "helper must be executable")
    root = Path(tempfile.mkdtemp(prefix="ebb-absent-app-probe-")).resolve()
    identity = root.stat()
    process, safe_to_remove = None, True
    result = {"helper": str(engine), "helperSHA256": hashlib.sha256(engine.read_bytes()).hexdigest(),
              "checks": [], "requestMilliseconds": []}
    try:
        home, temporary = root / "home", root / "tmp"
        home.mkdir(mode=0o700)
        temporary.mkdir(mode=0o700)
        app = home / "Applications" / "Ebb Absent Fixture.app"
        bundle_id = "org.example.ebbAbsentFixture." + uuid.uuid4().hex
        info = plistlib.dumps({"CFBundleIdentifier": bundle_id, "CFBundleName": "Ebb Absent Fixture",
                              "CFBundleShortVersionString": "1.0.0"})

        def make_app():
            (app / "Contents").mkdir(parents=True, mode=0o700)
            (app / "Contents" / "Info.plist").write_bytes(info)

        make_app()
        data = home / "Library" / "Preferences" / (bundle_id + ".plist")
        data.parent.mkdir(parents=True, mode=0o700)
        expected = b"owned absent-app preference\x00\x7f" * 32
        data.write_bytes(expected)
        cache = home / "Library" / "Caches" / bundle_id
        cache.mkdir(parents=True, mode=0o700)
        cached_file = cache / "cached.bin"
        cached_bytes = b"owned absent-app cache" * 128
        cached_file.write_bytes(cached_bytes)
        kept = home / "Library" / "Application Support" / "Ebb Absent Fixture" / "keep.bin"
        kept.parent.mkdir(parents=True, mode=0o700)
        kept.write_bytes(b"historical names are kept")
        agents = home / "Library" / "LaunchAgents"
        agents.mkdir(mode=0o700)
        historical_agent = agents / "earlier-service.plist"
        binary_agent = agents / (bundle_id + ".binary.plist")
        binary_argv = agents / "older-worker.plist"
        managed_agent = agents / (bundle_id + ".managed.plist")
        unrelated_agent = agents / "other-service.plist"
        unrelated_binary_agent = agents / "other-worker.plist"
        verified_agent = agents / "verified-before-removal.plist"
        replaced_agent = agents / "replacement.plist"
        worker = app / "Contents" / "MacOS" / "Worker"
        worker.parent.mkdir(mode=0o700)
        worker.write_bytes(b"owned fixture executable metadata")
        worker.chmod(0o700)
        target = str(worker)
        agent_fixtures = {
            historical_agent: plistlib.dumps({"Label": "org.example.fixture.worker", "ProgramArguments": [target, "--fixture-only"]}),
            binary_agent: plistlib.dumps({"Label": bundle_id + ".binary", "Program": target}, fmt=plistlib.FMT_BINARY),
            binary_argv: plistlib.dumps({"Label": bundle_id + ".binary-argv", "ProgramArguments": [target, "--fixture-only"]}, fmt=plistlib.FMT_BINARY),
            managed_agent: plistlib.dumps({"Label": bundle_id + ".managed", "BundleProgram": "Contents/MacOS/Managed"}),
            unrelated_agent: plistlib.dumps({"Label": "org.example.fixture.other", "Program": target.replace("Fixture.app", "Fixture Pro.app")}),
            unrelated_binary_agent: plistlib.dumps({"Label": bundle_id + ".rooted", "Program": target, "RootDirectory": "/alternate-fixture-root"}, fmt=plistlib.FMT_BINARY),
            verified_agent: plistlib.dumps({"Label": bundle_id + ".verified", "Program": target}),
            replaced_agent: plistlib.dumps({"Label": bundle_id + ".replacement", "Program": target}),
        }
        for path, definition in agent_fixtures.items():
            path.write_bytes(definition)
        trash = home / ".Trash"
        trash.mkdir(mode=0o700)
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            port = listener.getsockname()[1]
        environment = {"PATH": "/usr/bin:/bin", "TMPDIR": str(temporary),
                       "EBB_HOME": str(home), "EBB_SANDBOX": "1"}
        with tempfile.TemporaryFile() as log:
            safe_to_remove = False
            process = subprocess.Popen([str(engine), "serve", "--port", str(port)], env=environment,
                                       cwd=root, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
            state_root = home / ".local" / "state" / "ebb"
            deadline, discovered = time.monotonic() + 15, False
            while time.monotonic() < deadline:
                check(process.poll() is None, "owned helper exited during startup")
                try:
                    record = json.loads((state_root / "server.json").read_text())
                    discovered = (record.get("pid") == process.pid and record.get("port") == port
                                  and (state_root / "ui-token").is_file())
                    if discovered:
                        break
                except (FileNotFoundError, json.JSONDecodeError):
                    pass
                time.sleep(0.05)
            check(discovered, "owned helper discovery did not settle")
            base = "http://127.0.0.1:" + str(port) + "/api/v1"
            token = (state_root / "ui-token").read_text().strip()

            def call(method, route, body=None):
                return request(base, token, method, route, body)

            code, health = call("GET", "/health")
            check(code == 200 and "app-observation-review-v1" in health.get("capabilities", []),
                  "exact helper lacks observation-review capability")
            result["helperVersion"] = health.get("version")
            session = uuid.uuid4().hex
            code, state = call("POST", "/apps/presence", {"id": session})
            check(code == 200 and state.get("state") == "watching", "initial owned observation failed")
            route = "/apps/presence/" + session
            original = trash / "original.app"
            app.rename(original)
            replacement = agents / (".replacement-" + uuid.uuid4().hex)
            replacement.write_bytes(agent_fixtures[replaced_agent])
            replacement.replace(replaced_agent)

            def candidate():
                code, state = call("POST", route + "/refresh")
                check(code == 200 and state.get("state") == "watching" and len(state.get("candidates", [])) == 1,
                      "owned disappearance did not settle")
                return state["candidates"][0]["id"]

            def inspect(candidate_id, verified=True):
                identifier = uuid.uuid4().hex
                started = time.monotonic()
                code, state = call("POST", "/apps/inspections", {"id": identifier,
                                   "presence": {"session": session, "candidate": candidate_id}})
                check(code == 202 and state.get("path") == str(app), "fresh absent review not admitted")
                code, state = call("GET", "/apps/inspections/" + identifier + "?wait=1")
                result["requestMilliseconds"].append({"operation": "fresh-absent-review", "milliseconds": (time.monotonic() - started) * 1000})
                check(code == 200 and state.get("state") == "ready", "fresh absent review did not become ready")
                report = state["report"]
                check(report.get("applicationMissing") is True and all(item["role"] == "data" for item in report["locations"]),
                      "missing application became a removal target")
                measured = {item["path"] for item in report["locations"] if item["state"] == "measured" and item.get("bytes", 0) > 0}
                check({str(data), str(cache)} <= measured, "fresh exact data was not measured")
                historical = next((item for item in report["locations"] if item["path"] == str(kept.parent)), {})
                check(historical.get("state") == "kept" and historical.get("uncertain") is True and "bytes" not in historical,
                      "historical name match became an eligible measurement")
                locations = {item["path"]: item for item in report["locations"]}
                for path, label, program, kind, match in [
                    (historical_agent, "org.example.fixture.worker", target, "program", "earlier-path"),
                    (binary_agent, bundle_id + ".binary", target, "program", "verified-earlier" if verified else "earlier-path"),
                    (binary_argv, bundle_id + ".binary-argv", target, "program", "verified-earlier" if verified else "earlier-path"),
                    (managed_agent, bundle_id + ".managed", "Contents/MacOS/Managed", "bundle-relative", "recorded"),
                    (verified_agent, bundle_id + ".verified", target, "program", "verified-earlier" if verified else "earlier-path"),
                    (replaced_agent, bundle_id + ".replacement", target, "program", "earlier-path"),
                ]:
                    item = locations.get(str(path), {})
                    reference = dict(item.get("launchAgent", {}))
                    checked_at = reference.pop("observedAt", "")
                    registration = reference.pop("registration", "")
                    check(bool(checked_at) == (match == "verified-earlier"), "incorrect app-watch verification time")
                    check(registration in ("", "unverified"), "an owned sandbox must not consult host launchd")
                    check(item.get("state") == "kept" and item.get("uncertain") is True and "bytes" not in item
                          and reference == {"label": label, "target": program, "targetKind": kind, "match": match},
                          "historical configuration lacked evidence or became eligible")
                check(str(unrelated_agent) not in locations, "a similarly named app path became related")
                check(str(unrelated_binary_agent) not in locations, "an alternate-root binary declaration became related")
                check("--fixture-only" not in json.dumps(report), "the report included a private program argument")
                return identifier

            def review(identifier):
                started = time.monotonic()
                code, plan = call("POST", "/plans", {"app": str(app), "appInspection": identifier,
                                  "appPaths": [str(data), str(cache)], "source": "native-absent-smoke"})
                result["requestMilliseconds"].append({"operation": "review-plan", "milliseconds": (time.monotonic() - started) * 1000})
                check(code == 200 and plan.get("needsApproval") is True and len(plan["items"]) == 2
                      and all(not item.get("blocked") for item in plan["items"]), "fresh data plan failed")
                return plan

            first_candidate = candidate()
            identifier = inspect(first_candidate)
            for path in (historical_agent, binary_agent, binary_argv, managed_agent, verified_agent, replaced_agent):
                code, _ = call("POST", "/plans", {"app": str(app), "appInspection": identifier,
                               "appPaths": [str(path)], "source": "native-absent-smoke"})
                check(code == 400, "historical LaunchAgent entered the cleanup review")
            plan = review(identifier)
            code, _ = call("POST", "/plans/" + plan["id"] + "/execute")
            check(code == 409 and data.read_bytes() == expected and cached_file.read_bytes() == cached_bytes,
                  "approval was bypassed")
            code, _ = call("POST", "/plans/" + plan["id"] + "/approve")
            check(code == 200, "approve failed")
            started = time.monotonic()
            code, receipt = call("POST", "/plans/" + plan["id"] + "/execute")
            result["requestMilliseconds"].append({"operation": "approved-execute", "milliseconds": (time.monotonic() - started) * 1000})
            check(code == 200 and receipt.get("done") == 2 and receipt.get("refused") == 0 and receipt.get("failed") == 0
                  and len(receipt["ops"]) == 2 and all(op.get("trashUrl") for op in receipt["ops"]), "approved data Trash failed")
            check(not data.exists() and not cache.exists() and original.exists() and kept.exists(), "cleanup affected wrong locations")
            for op in receipt["ops"]:
                code, _ = call("POST", "/ops/" + op["id"] + "/undo")
                check(code == 204, "owned data Undo failed")
            check(data.read_bytes() == expected and cached_file.read_bytes() == cached_bytes, "Undo changed owned bytes")
            result["checks"].append("real native absence lookup, fresh exact data review, approval, two-item Trash and byte-exact Undo")
            result["checks"].append("missing bundle excluded; historical name location kept and unmeasured")
            result["checks"].append("unchanged app-watch evidence survives removal, same-byte replacement has only declared-path evidence, and all historical plists stay kept")

            identifier = inspect(first_candidate)
            plan = review(identifier)
            code, _ = call("POST", "/plans/" + plan["id"] + "/approve")
            check(code == 200, "reinstall review approval failed")
            make_app()
            code, _ = call("POST", "/plans/" + plan["id"] + "/execute")
            check(code == 409 and data.read_bytes() == expected and cached_file.read_bytes() == cached_bytes,
                  "same-version reinstall did not refuse old review")
            code, state = call("POST", route + "/refresh")
            check(code == 200 and state.get("candidates") == [], "reinstall did not resolve history")
            app.rename(trash / "reinstalled.app")
            second_candidate = candidate()
            check(second_candidate != first_candidate, "new disappearance reused a retired handle")
            identifier = inspect(second_candidate, verified=False)
            plan = review(identifier)
            code, _ = call("DELETE", route + "/candidates/" + second_candidate)
            check(code == 200, "candidate dismissal failed")
            code, _ = call("POST", "/plans/" + plan["id"] + "/approve")
            check(code == 410, "dismissed owner kept pending approval authority")
            code, _ = call("POST", "/plans/" + plan["id"] + "/execute")
            check(code == 410, "dismissed owner kept pending execution authority")
            code, _ = call("GET", "/apps/inspections/" + identifier)
            check(code == 410, "dismissed owner kept measured report authority")
            result["checks"].append("same-version reinstall refuses old plan; new cycle gets new handle; dismissal retires pending scopes/approval/execution")
            code, _ = call("DELETE", route)
            check(code == 204, "stop failed")
            code, status = call("GET", "/status")
            check(code == 200 and status.get("last") is None and data.read_bytes() == expected
                  and cached_file.read_bytes() == cached_bytes and kept.read_bytes() == b"historical names are kept",
                  "private review changed unrelated data or created a global scan")
            check(all(path.read_bytes() == definition for path, definition in agent_fixtures.items()),
                  "application review changed a kept helper configuration")
            result["globalScanCreated"] = False
            result["nativeAppLaunchedOrRegistered"] = False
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
            check(root.resolve() == root and (current.st_dev, current.st_ino, current.st_uid)
                  == (identity.st_dev, identity.st_ino, os.getuid()), "owned fixture root changed")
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
