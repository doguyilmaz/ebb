#!/usr/bin/env python3
"""Check a packaged helper against an exclusively owned, sandboxed app fixture."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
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


def run(engine, output, configuration_references=False, other_installations=False, protected_locations=False):
    # The reference reader reports canonical paths, including under macOS /var.
    scratch = Path(tempfile.mkdtemp(prefix="ebb-native-app-inspection-")).resolve()
    identity = scratch.stat()
    owner = {"safeToRemove": True}
    result = None
    try:
        result = run_owned(engine, scratch, owner, configuration_references, other_installations, protected_locations)
    finally:
        if owner["safeToRemove"]:
            current = scratch.lstat()
            check((current.st_dev, current.st_ino, current.st_uid) == (identity.st_dev, identity.st_ino, os.getuid()) and not scratch.is_symlink(), "owned fixture directory identity changed")
            shutil.rmtree(scratch)
            if result is not None:
                result["fixtureRemovedAfterOwnerExit"] = True
    if output:
        output.write_text(json.dumps(result, indent=2) + "\n")
    print("all packaged app inspection, review, reset, removal and undo checks passed")


def run_owned(engine, scratch, owner, configuration_references=False, other_installations=False, protected_locations=False):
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
    executable = contents / "MacOS" / "Fixture"
    executable.parent.mkdir(mode=0o700)
    shutil.copyfile("/usr/bin/true", executable)
    executable.chmod(0o700)
    entitlement_file = scratch / "owned-entitlements.plist"
    declared_group = "group.org.example.ebbInspectionSuite"

    def sign(groups):
        entitlement_file.write_bytes(plistlib.dumps({"com.apple.security.application-groups": groups}))
        try:
            subprocess.run(["/usr/bin/codesign", "--force", "--sign", "-", "--timestamp=none", "--entitlements", str(entitlement_file), str(app)], check=True, capture_output=True)
        except subprocess.CalledProcessError as error:
            raise RuntimeError("Owned fixture signing failed: " + error.stderr.decode("utf-8", errors="replace")[-2048:]) from error

    resources = contents / "Resources"
    resources.mkdir(mode=0o700)
    payload = resources / "payload.bin"
    payload.write_bytes(b"owned bundle fixture" * 1024)
    preferences = home / "Library" / "Preferences" / "com.example.ebbInspectionFixture.plist"
    preferences.parent.mkdir(parents=True, mode=0o700)
    preferences.write_bytes(b"owned preferences")
    cache = home / "Library" / "Caches" / "com.example.ebbInspectionFixture"
    cache.mkdir(parents=True, mode=0o700)
    cached_file = cache / "cache.bin"
    cached_file.write_bytes(b"owned cache" * 1024)
    group_files = []
    for directory in ["Group Containers", "Application Scripts"]:
        file = home / "Library" / directory / declared_group / "keep.bin"
        file.parent.mkdir(parents=True, mode=0o700)
        file.write_bytes(b"shared owned fixture bytes")
        group_files.append(file)
    registration = home / "Library/Application Support/Google/Chrome/NativeMessagingHosts/different.registration.json"
    registration.parent.mkdir(parents=True, mode=0o700)
    registration.write_text(json.dumps({"name": "different.registration", "type": "stdio", "path": str(executable), "allowed_origins": ["dummy-origin"]}))
    unrelated_registration = registration.with_name("another.app.json")
    unrelated_registration.write_text(json.dumps({"type": "stdio", "path": "/Applications/Unrelated.app/Contents/MacOS/Host"}))
    container = home / "Library/Containers/01234567-89AB-CDEF-0123-456789ABCDEF"
    container.mkdir(parents=True, mode=0o700)
    container_metadata = container / ".com.apple.containermanagerd.metadata.plist"
    container_metadata.write_bytes(plistlib.dumps({"MCMMetadataIdentifier": "com.example.ebbInspectionFixture", "UnrelatedPrivateValue": "owned-private-metadata"}, fmt=plistlib.FMT_BINARY))
    container_document = container / "Data/Documents/owned.txt"
    container_document.parent.mkdir(parents=True, mode=0o700)
    container_document.write_bytes(b"owned personal container fixture")
    personal_document = home / "Documents/owned-personal-document.txt"
    personal_document.parent.mkdir(parents=True, mode=0o700)
    personal_document.write_bytes(b"owned document: never selected or changed by a history review")
    history_root = home / "Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments"
    history_root.mkdir(parents=True, mode=0o700)
    history_lists = [history_root / ("com.example.ebbInspectionFixture." + suffix) for suffix in ["sfl2", "sfl3", "sfl4"]]
    for index, file in enumerate(history_lists):
        # Discovery is deliberately metadata-only, not an archive/bookmark reader.
        file.write_bytes(("owned history format " + str(index) + "\n" + str(personal_document)).encode())
    unrelated_history = history_root / "com.example.ebbInspectionFixture.helper.sfl3"
    unrelated_history.write_bytes(b"another component's history stays kept")
    global_history = history_root.parent / "com.apple.LSSharedFileList.RecentDocuments.sfl3"
    global_history.write_bytes(b"global recent document list stays kept")
    other = home / "Applications/Other Fixture.app/Contents"
    other_executable = other / "MacOS/Other"
    other_executable.parent.mkdir(parents=True, mode=0o700)
    (other / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "org.fixture.Other", "CFBundleName": "Other Fixture", "CFBundleExecutable": "Other"}))
    shutil.copyfile("/usr/bin/true", other_executable)
    other_executable.chmod(0o700)
    agents = home / "Library/LaunchAgents"
    agents.mkdir(parents=True, mode=0o700)
    launch_agent = agents / "daily-render-worker.plist"
    conflicting_agent = agents / "com.example.ebbInspectionFixture.other.plist"
    personal_agent = agents / "scheduled-project-export.plist"
    other_agent = agents / "other-application-worker.plist"
    launch_agent.write_bytes(plistlib.dumps({"Label": "com.example.ebbInspectionFixture.helper", "ProgramArguments": [str(executable)]}))
    conflicting_agent.write_bytes(plistlib.dumps({"Label": "com.example.ebbInspectionFixture.other", "Program": str(other_executable)}))
    personal_agent.write_bytes(plistlib.dumps({"Label": "org.fixture.PersonalSchedule", "Program": str(executable)}))
    other_agent.write_bytes(plistlib.dumps({"Label": "org.fixture.Other.worker", "Program": str(other_executable)}))
    sign([declared_group])
    expected = {path: path.read_bytes() for path in [payload, preferences, cached_file, executable, registration, unrelated_registration, container_metadata, container_document, personal_document, unrelated_history, global_history, launch_agent, conflicting_agent, personal_agent, other_agent, other_executable, *history_lists, *group_files]}
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
    environment = {"PATH": "/usr/bin:/bin", "TMPDIR": str(temporary), "EBB_HOME": str(home), "EBB_SANDBOX": "1"}
    process = None
    result = {"helper": str(engine), "helperSHA256": hashlib.sha256(engine.read_bytes()).hexdigest(), "checks": [], "globalScanCreated": False, "inspectionMilliseconds": []}
    try:
        with tempfile.TemporaryFile() as log:
            owner["safeToRemove"] = False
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

            def read_inspection():
                identifier = uuid.uuid4().hex
                code, _ = request(base, token, "POST", "/apps/inspections", {"id": identifier, "path": str(app)})
                check(code == 202, "owned application check was not accepted")
                code, checked = request(base, token, "GET", "/apps/inspections/" + identifier + "?wait=1")
                check(code == 200 and checked.get("state") == "ready", "owned application check did not become ready")
                return identifier, checked

            def inspect(label_conflict=None):
                code, observed = request(base, token, "POST", "/apps/catalogue", {})
                check(code == 200 and re.fullmatch(r"[a-f0-9]{64}", observed.get("revision", "")), "catalogue observation tag missing")
                metadata = next((item for item in observed["apps"] if item["path"] == str(app)), {})
                check(re.fullmatch(r"[a-f0-9]{64}", metadata.get("metadataRevision", "")) is not None, "bundle metadata observation tag missing")
                started = time.monotonic()
                identifier, checked = read_inspection()
                check(checked["report"].get("catalogueRevision") == observed["revision"], "inspection is linked to a different catalogue observation")
                check(checked["report"]["application"].get("metadataRevision") == metadata["metadataRevision"], "inspection metadata observation changed unexpectedly")
                signature = checked["report"].get("signature", {})
                check(signature.get("state") == "recorded" and signature.get("adHoc") is True and signature.get("metadataChecked") is True and declared_group in signature.get("groups", []), "native declared signature metadata missing from packaged helper")
                locations = checked["report"]["locations"]
                for file in group_files:
                    location = next((item for item in locations if item["path"] == str(file.parent)), None)
                    check(location is not None and location.get("relation") == "entitlement" and location.get("shared") is True and location.get("state") == "kept" and "bytes" not in location, "declared shared group did not stay kept and unmeasured")
                measured = {item["path"] for item in locations if item["state"] == "measured" and "bytes" in item and "alloc" in item and not item.get("reason") and not item.get("shared") and not item.get("uncertain")}
                check({str(app), str(preferences), str(cache)} <= measured, "fixture related locations were not eligible measurements")
                check(all(re.fullmatch(r"[a-f0-9]{64}", item.get("observationRevision", "")) if item["path"] in measured
                          else "observationRevision" not in item for item in locations), "location observations did not match eligible measurements")
                kept_agent = next((item for item in locations if item["path"] == str(conflicting_agent)), None)
                check(kept_agent is not None and kept_agent.get("state") == "kept" and kept_agent.get("uncertain") is True, "a filename match admitted a LaunchAgent for another app")
                schedule = next((item for item in locations if item["path"] == str(personal_agent)), None)
                check(schedule is not None and schedule.get("state") == "kept" and schedule.get("uncertain") is True
                      and schedule.get("launchAgent", {}).get("match") == "program-path",
                      "a program reference did not stay visible as kept with its independent label")
                check(all(item["path"] != str(other_agent) for item in locations), "unrelated program appeared in the selected app's file check")
                if label_conflict is None:
                    verified = next((item for item in locations if item["path"] == str(launch_agent)), {})
                    check(str(launch_agent) in measured and verified.get("relation") == "launch-agent-reference"
                          and verified.get("launchAgent", {}).get("match") == "verified",
                          "differently named LaunchAgent did not match its verified program and label")
                else:
                    ambiguous = next(item for item in locations if item["path"] == str(launch_agent))
                    check(ambiguous.get("state") == "kept" and ambiguous.get("uncertain") is True
                          and ambiguous.get("launchAgent", {}).get("conflictPath") == str(label_conflict)
                          and str(launch_agent) not in measured, "same-label conflict did not preserve the verified configuration")
                connection = next((item for item in locations if item["path"] == str(registration)), None)
                check(connection is not None and connection.get("relation") == "native-host" and connection.get("nativeHost") == {"browser": "Google Chrome", "program": str(executable)}, "native browser reference missing")
                check(str(registration) in measured and str(unrelated_registration) not in measured, "native registration selection was not exact")
                check("dummy-origin" not in json.dumps(connection), "browser origin list escaped into the report")
                container_reference = next((item for item in locations if item["path"] == str(container)), None)
                check(container_reference is not None and container_reference.get("relation") == "container-metadata" and container_reference.get("containerMetadata") == {"identifier": "com.example.ebbInspectionFixture", "metadataPath": str(container_metadata)}, "container identity reference missing")
                check(str(container) in measured and "owned-private-metadata" not in json.dumps(container_reference), "container metadata was ineligible or leaked unrelated fields")
                for file in history_lists:
                    history_location = next((item for item in locations if item["path"] == str(file)), None)
                    check(history_location is not None and history_location.get("relation") == "recent-documents" and str(file) in measured, "exact recent-document history not measured with its own relationship")
                    check(str(personal_document) not in json.dumps(history_location), "history content was exposed by metadata discovery")
                check(not {str(unrelated_history), str(global_history), str(personal_document)} & measured, "history discovery broadened to documents or unrelated lists")
                result["inspectionMilliseconds"].append(round((time.monotonic() - started) * 1000, 3))
                return identifier

            def review(identifier, paths):
                code, plan = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier, "appPaths": [str(path) for path in paths], "source": "native-app-smoke"})
                check(code == 200 and plan["needsApproval"], "owned private review was not created with explicit approval")
                scope = plan.get("appReview", {})
                check(scope.get("path") == str(app) and scope.get("name") == "Ebb Inspection Fixture" and scope.get("applicationMissing") is False, "review lost its installed-app identity")
                outside = {location["path"]: location for location in scope.get("outside", [])}
                check(not {str(path) for path in paths} & outside.keys(), "a selected path was described as outside the review")
                check((str(app) in outside) == (app not in paths), "the review misidentified whether it included the app")
                if app not in paths:
                    check(outside[str(app)].get("disposition") == "unselected", "the unchecked app was not identified as such")
                for file in group_files:
                    kept = outside.get(str(file.parent), {})
                    check(kept.get("reason") and kept.get("disposition") == "kept", "review lost the protection reason for shared files")
                check(all(not item.get("blocked") for item in plan["items"]), "owned private review contains a blocked item")
                for item in plan["items"]:
                    context = item.get("appContext", {})
                    check(context.get("name") == "Ebb Inspection Fixture" and context.get("role") == ("application" if item["path"] == str(app) else "data"), "review lost its selected-app context")
                    if item["path"] == str(registration):
                        check(context.get("relation") == "native-host" and context.get("browser") == "Google Chrome" and context.get("program") == str(executable), "review lost its exact browser connection")
                    if item["path"] == str(launch_agent):
                        check(context.get("serviceLabel") == "com.example.ebbInspectionFixture.helper" and context.get("program") == str(executable)
                              and item["action"].get("unload") is True, "review lost its exact background helper or unload effect")
                    if item["path"] == str(container):
                        check(context.get("relation") == "container-metadata" and context.get("identifier") == "com.example.ebbInspectionFixture", "review lost its recorded container identity")
                    if item["path"] in {str(file) for file in history_lists}:
                        check(context.get("relation") == "recent-documents", "review lost its personal-history relationship")
                code, saved = request(base, token, "GET", "/plans/" + plan["id"])
                check(code == 200 and saved["items"] == plan["items"] and saved.get("appReview") == scope, "saved review changed its recorded item context or scope")
                code, _ = request(base, token, "POST", "/plans/" + plan["id"] + "/approve")
                check(code == 200, "owned private review could not be approved")
                return plan

            def execute(plan, count):
                code, receipt = request(base, token, "POST", "/plans/" + plan["id"] + "/execute")
                check(code == 200 and receipt["done"] == count and receipt["failed"] == 0 and receipt["refused"] == 0, "owned operation did not complete with exact receipts")
                check(len(receipt["ops"]) == count and all(op.get("trashUrl") for op in receipt["ops"]), "owned operation has no restorable Trash receipts")
                contexts = {item["path"]: item.get("appContext") for item in plan["items"]}
                check(all(op.get("appContext") == contexts[op["path"]] for op in receipt["ops"]), "execution lost recorded app context")
                return receipt

            if protected_locations:
                code, settings = request(base, token, "GET", "/settings")
                check(code == 200, "fixture protection unavailable")
                rules = {str(app): "~/Applications/**/payload.bin", str(preferences): str(preferences)}
                code, _ = request(base, token, "POST", "/settings", {"protect": settings["protect"] + list(rules.values())})
                check(code == 200, "fixture protection was not saved")
                identifier, checked = read_inspection()
                rows = {item["path"]: item for item in checked["report"]["locations"]}
                for path, rule in rules.items():
                    row = rows[path]
                    check(row["state"] == "kept" and rule in row["reason"] and "bytes" not in row and "observationRevision" not in row,
                          "protected location lost its review status")
                check("Contents/Resources/payload.bin" in rows[str(app)]["reason"], "the wildcard did not identify the actual protected child")
                code, plan = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier, "appPaths": [str(cache)]})
                check(code == 200 and [item["path"] for item in plan["items"] if not item.get("blocked")] == [str(cache)], "unprotected cache did not reach review")
                outside = {item["path"]: item for item in plan["appReview"]["outside"]}
                check(all(outside[path]["disposition"] == "kept" and rule in outside[path]["reason"] for path, rule in rules.items()),
                      "review did not explain what stays")
                code, _ = request(base, token, "POST", "/plans/" + plan["id"] + "/discard")
                check(code == 204, "cache review was not discarded")
                code, _ = request(base, token, "POST", "/settings", {"protect": settings["protect"]})
                check(code == 200, "fixture protection could not be restored")
                result["checks"].append("live inspection and cache review explain both the protected preference and the protected item in the app")

            identifier = inspect()
            result["checks"].append("catalogue and bundle observation tags match the owned inspection")
            code, refused_group = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier, "appPaths": [str(group_files[0].parent)], "source": "native-app-smoke"})
            check(code == 400 and "not measured as an eligible application item" in refused_group.get("error", ""), "shared group selection was not refused at the API boundary")
            result["checks"].append("native declared signature and kept group locations; group plan refused")
            for kept_plist in (conflicting_agent, personal_agent, other_agent):
                code, _ = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier, "appPaths": [str(kept_plist)], "source": "native-app-smoke"})
                check(code == 400, "a mismatched or unrelated LaunchAgent entered review")
            agent_review = review(identifier, [launch_agent])
            launch_agent.write_bytes(plistlib.dumps({"Label": "com.example.ebbInspectionFixture.helper", "Program": str(other_executable)}))
            code, stale_agent = request(base, token, "POST", "/plans/" + agent_review["id"] + "/execute")
            check(code == 409 and stale_agent.get("code") == "app-inspection-changed" and launch_agent.exists(), "changed LaunchAgent was removed")
            code, _ = request(base, token, "POST", "/plans/" + agent_review["id"] + "/discard")
            check(code == 204, "changed LaunchAgent review could not be discarded")
            launch_agent.write_bytes(expected[launch_agent])
            label_review = review(inspect(), [launch_agent])
            same_label = agents / "independent-background-helper.plist"
            same_label_bytes = plistlib.dumps({"Label": "com.example.ebbInspectionFixture.helper", "Program": str(other_executable)}, fmt=plistlib.FMT_BINARY)
            same_label.write_bytes(same_label_bytes)
            code, stale_agent = request(base, token, "POST", "/plans/" + label_review["id"] + "/execute")
            check(code == 409 and stale_agent.get("code") == "app-inspection-changed", "a newly conflicting label did not retire approval")
            check(launch_agent.read_bytes() == expected[launch_agent] and same_label.read_bytes() == same_label_bytes, "same-label refusal changed a configuration")
            identifier = inspect(label_conflict=same_label)
            code, _ = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier, "appPaths": [str(launch_agent)], "source": "native-app-smoke"})
            check(code == 400, "same-label configuration could still enter a fresh review")
            code, _ = request(base, token, "POST", "/plans/" + label_review["id"] + "/discard")
            check(code == 204, "conflicting LaunchAgent review could not be discarded")
            same_label.unlink()
            result["checks"].append("a second plist with the same label retires a previously approved review and blocks a fresh review")
            agent_receipt = execute(review(inspect(), [launch_agent]), 1)
            check(not launch_agent.exists() and conflicting_agent.read_bytes() == expected[conflicting_agent] and other_executable.read_bytes() == expected[other_executable], "exact LaunchAgent review touched another target")
            code, _ = request(base, token, "POST", "/ops/" + agent_receipt["ops"][0]["id"] + "/undo")
            check(code == 204 and launch_agent.read_bytes() == expected[launch_agent], "LaunchAgent did not restore byte-for-byte")
            result["checks"].append("mismatched LaunchAgent is kept and rejected; verified program supports exact Trash/Undo and changed-program refusal")
            identifier = inspect()
            for unselected in [registration.parent, unrelated_registration, executable]:
                code, refused = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier, "appPaths": [str(unselected)], "source": "native-app-smoke"})
                check(code == 400, "browser reference broadened selection beyond the exact registration")
            connection_review = review(identifier, [registration])
            result["checks"].append("prepared and saved reviews retain exact selected-app relationship context")
            registration.write_bytes(expected[registration] + b" ")
            code, stale_connection = request(base, token, "POST", "/plans/" + connection_review["id"] + "/execute")
            check(code == 409 and stale_connection.get("code") == "app-inspection-changed" and registration.exists(), "changed browser registration was removed")
            code, _ = request(base, token, "POST", "/plans/" + connection_review["id"] + "/discard")
            check(code == 204, "changed browser review could not be discarded")
            registration.write_bytes(expected[registration])
            connection_reset = execute(review(inspect(), [registration]), 1)
            check(not registration.exists() and app.exists() and unrelated_registration.read_bytes() == expected[unrelated_registration], "connection-only removal touched another target")
            code, _ = request(base, token, "POST", "/ops/" + connection_reset["ops"][0]["id"] + "/undo")
            check(code == 204 and registration.read_bytes() == expected[registration], "browser registration did not restore byte-for-byte")
            result["checks"].append("exact native-host reference, stale rejection, connection-only Trash and byte-for-byte Undo")
            identifier = inspect()
            for unselected in [container.parent, container_metadata, container_document.parent]:
                code, _ = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier, "appPaths": [str(unselected)], "source": "native-app-smoke"})
                check(code == 400, "container selection broadened beyond the measured scope")
            container_review = review(identifier, [container])
            container_metadata.write_bytes(plistlib.dumps({"MCMMetadataIdentifier": "com.example.Other"}, fmt=plistlib.FMT_BINARY))
            code, changed_container = request(base, token, "POST", "/plans/" + container_review["id"] + "/execute")
            check(code == 409 and changed_container.get("code") == "app-inspection-changed" and container_document.exists(), "changed container identity retained deletion authority")
            code, _ = request(base, token, "POST", "/plans/" + container_review["id"] + "/discard")
            check(code == 204, "changed container review could not be discarded")
            container_metadata.write_bytes(expected[container_metadata])
            container_reset = execute(review(inspect(), [container]), 1)
            check(not container.exists() and app.exists() and preferences.exists(), "container-only removal changed another target")
            code, _ = request(base, token, "POST", "/ops/" + container_reset["ops"][0]["id"] + "/undo")
            check(code == 204 and container_metadata.read_bytes() == expected[container_metadata] and container_document.read_bytes() == expected[container_document], "container did not restore byte-for-byte")
            result["checks"].append("native binary container identity, exact selection, stale rejection, container-only Trash and byte-for-byte Undo")
            identifier = inspect()
            for unselected in [history_root, history_root.parent, unrelated_history, global_history, personal_document]:
                code, _ = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier, "appPaths": [str(unselected)], "source": "native-app-smoke"})
                check(code == 400, "personal-history review admitted a document, parent or unrelated list")
            history_review = review(identifier, [history_lists[1]])
            history_lists[1].write_bytes(b"changed after history review")
            code, changed_history = request(base, token, "POST", "/plans/" + history_review["id"] + "/execute")
            check(code == 409 and changed_history.get("code") == "app-inspection-changed" and history_lists[1].exists(), "changed personal history retained removal authority")
            code, _ = request(base, token, "POST", "/plans/" + history_review["id"] + "/discard")
            check(code == 204, "stale history review could not be discarded")
            history_lists[1].write_bytes(expected[history_lists[1]])
            history_reset = execute(review(inspect(), history_lists), 3)
            check(all(not file.exists() for file in history_lists) and app.exists(), "exact history-only removal did not preserve the application")
            for file in [personal_document, unrelated_history, global_history]:
                check(file.read_bytes() == expected[file], "history removal changed an unselected document or list")
            for operation in reversed(history_reset["ops"]):
                code, _ = request(base, token, "POST", "/ops/" + operation["id"] + "/undo")
                check(code == 204, "history operation could not be restored")
            check(all(file.read_bytes() == expected[file] for file in history_lists), "history list did not restore byte-for-byte")
            result["checks"].append("exact sfl2/sfl3/sfl4 history, changed-list rejection, history-only Trash and byte-for-byte Undo; documents and other lists unchanged")
            identifier = inspect()
            stale = review(identifier, [preferences])
            code, baseline_ops = request(base, token, "GET", "/ops")
            check(code == 200, "operation history is unavailable before the stale review")
            def observation(inspection_id, path):
                code, checked = request(base, token, "GET", "/apps/inspections/" + inspection_id)
                check(code == 200 and checked.get("state") == "ready", "owned observation was unavailable")
                return next(item for item in checked["report"]["locations"] if item["path"] == str(path))

            original = observation(identifier, preferences)
            stable = observation(identifier, cache)
            unrelated = preferences.with_name("org.fixture.unrelated.plist")
            unrelated.write_bytes(b"unselected")
            repeated = inspect()
            check(observation(repeated, preferences) == original and observation(repeated, cache) == stable,
                  "an unrelated file changed the observed selections")
            prior_preferences = scratch / "original-preferences"
            preferences.rename(prior_preferences)
            replacement = b"x" * len(expected[preferences])
            preferences.write_bytes(replacement)
            rechecked = inspect()
            current = observation(rechecked, preferences)
            check(current["bytes"] == original["bytes"] and current["observationRevision"] != original["observationRevision"],
                  "same-size replacement retained the previous location revision")
            check(observation(rechecked, cache) == stable, "replacement cleared an unrelated cache observation")
            code, changed = request(base, token, "POST", "/plans/" + stale["id"] + "/execute")
            check(code == 409 and changed.get("code") == "app-inspection-changed", "changed owned data was not refused")
            check(app.exists() and preferences.read_bytes() == replacement and prior_preferences.read_bytes() == expected[preferences]
                  and unrelated.read_bytes() == b"unselected", "refused review changed fixture contents")
            code, reviews = request(base, token, "GET", "/reviews")
            check(code == 200 and all(row["plan"]["id"] != stale["id"] for row in reviews["reviews"]),
                  "refused review remained available in the saved list")
            for method, route in [("GET", "/reviews/" + stale["id"]), ("POST", "/plans/" + stale["id"] + "/approve")]:
                code, unavailable = request(base, token, method, route)
                check(code == 409 and unavailable.get("code") == "app-inspection-changed", "refused review could be reopened or approved")
            prior_preferences.replace(preferences)
            code, retired = request(base, token, "POST", "/plans/" + stale["id"] + "/execute")
            check(code == 409 and retired.get("code") == "app-inspection-changed", "restoring the original file revived a refused review")
            code, after_ops = request(base, token, "GET", "/ops")
            check(code == 200 and after_ops == baseline_ops and preferences.read_bytes() == expected[preferences],
                  "a refused or retired review wrote an operation or changed preferences")
            code, _ = request(base, token, "POST", "/plans/" + stale["id"] + "/discard")
            check(code == 204, "stale fixture review was not discarded")
            result["checks"].append("same-size replacement retires the saved review; reopening, approval and replay after restoration stay refused")
            signed_review = review(inspect(), [preferences])
            sign([declared_group, "group.org.example.ebbAddedAfterReview"])
            code, changed_signature = request(base, token, "POST", "/plans/" + signed_review["id"] + "/execute")
            check(code == 409 and changed_signature.get("code") == "app-inspection-changed" and preferences.exists(), "changed signing metadata reused an old data review")
            code, _ = request(base, token, "POST", "/plans/" + signed_review["id"] + "/discard")
            check(code == 204, "changed-signature review could not be discarded")
            expected[executable] = executable.read_bytes()
            check(not (home / "Library/Group Containers/group.org.example.ebbAddedAfterReview").exists(), "signature reading created an absent group container")
            result["checks"].append("changed signing metadata refused and missing containers not created")
            reset = execute(review(inspect(), [preferences]), 1)
            check(app.exists() and not preferences.exists(), "owned reset did not keep its application")
            code, _ = request(base, token, "POST", "/ops/" + reset["ops"][0]["id"] + "/undo")
            check(code == 204 and preferences.read_bytes() == expected[preferences], "owned reset receipt could not restore exact data")
            result["checks"].append("data-only reset and exact undo")
            if configuration_references:
                check("app-configuration-references-v1" in health["capabilities"], "signed configuration-check capability missing")
                settings = home / ".zshrc"
                settings.write_text(f'FixturePrivateValue=owned-private-sentinel\nexport TOOL="{executable}"\n# "{app}.backup"\n')
                expected[settings] = settings.read_bytes()
                code, _ = request(base, token, "GET", "/ops/" + reset["ops"][0]["id"] + "/configuration-references")
                check(code == 404, "data-only receipt could request configuration lookup")
            removal = execute(review(inspect(), [app, preferences, cache, registration, container]), 5)
            check(not app.exists() and not preferences.exists() and not cache.exists() and not registration.exists() and not container.exists(), "owned app removal left a selected path behind")
            check(all(file.read_bytes() == expected[file] for file in group_files), "app removal changed shared group data")
            if configuration_references:
                app_operation = next(op for op in removal["ops"] if op["path"] == str(app))
                references_route = "/ops/" + app_operation["id"] + "/configuration-references"
                before = (state / "oplog.jsonl").read_bytes()
                code, references = request(base, token, "GET", references_route)
                check(code == 200 and references["operationId"] == app_operation["id"] and references["originalPath"] == str(app)
                      and references["locations"] == [{"path": str(settings), "line": 2}], "wrong recorded app configuration matches")
                check("owned-private-sentinel" not in json.dumps(references) and settings.read_bytes() == expected[settings]
                      and (state / "oplog.jsonl").read_bytes() == before, "configuration check changed data or returned settings text")
            for operation in reversed(removal["ops"]):
                code, _ = request(base, token, "POST", "/ops/" + operation["id"] + "/undo")
                check(code == 204, "owned app operation could not be restored")
            check(all(path.read_bytes() == data for path, data in expected.items()), "restored owned content differs")
            if configuration_references:
                code, _ = request(base, token, "GET", references_route)
                check(code == 409, "restored application could request configuration lookup")
                result["checks"].append("read-only configuration check returns the exact app reference and retires after Undo")
            result["checks"].append("app and related files removed to owned Trash and restored")
            code, history = request(base, token, "GET", "/ops/page?limit=100")
            check(code == 200, "recorded history could not be read")
            by_id = {op["id"]: op for op in history["ops"]}
            for operation in removal["ops"] + history_reset["ops"]:
                for receipt_id in [operation["id"], "undo-" + operation["id"]]:
                    check(by_id.get(receipt_id, {}).get("appContext") == operation["appContext"], "saved cleanup or restore receipt lost app context")
            result["checks"].append("execution, saved paged history and restore preserve exact recorded app relationships")
            second = home / "Applications/Second Inspection Fixture.app"
            shutil.copytree(app, second)
            identifier = uuid.uuid4().hex
            code, _ = request(base, token, "POST", "/apps/inspections", {"id": identifier, "path": str(app)})
            check(code == 202, "shared-file inspection did not start")
            code, checked = request(base, token, "GET", "/apps/inspections/" + identifier + "?wait=1")
            check(code == 200 and checked.get("state") == "ready", "shared-file inspection did not complete")
            locations = {item["path"]: item for item in checked["report"]["locations"]}
            match = {"name": "Ebb Inspection Fixture", "bundleId": "com.example.ebbInspectionFixture",
                     "path": str(second), "kind": "same-identifier"}
            if other_installations:
                check(checked["report"].get("otherInstallations") == [match], "inspection did not record the other installation independently")
                code, plan = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier,
                                     "appPaths": [str(app)], "source": "native-app-smoke"})
                check(code == 200 and [item["path"] for item in plan["items"]] == [str(app)] and
                      plan["appReview"].get("otherInstallations") == [match], "app-only review did not distinguish the two installations")
                code, _ = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier,
                                  "appPaths": [str(second)], "source": "native-app-smoke"})
                check(code == 400, "the copy outside the review acquired removal authority")
                result["checks"].append("review targets only the selected installation and records the other copy")
            for shared in [preferences, container, registration]:
                item = locations.get(str(shared), {})
                check(item.get("state") == "kept" and item.get("shared") is True and item.get("otherApplication") == match,
                      "shared location did not name the exact other installation")
                code, _ = request(base, token, "POST", "/plans", {"app": str(app), "appInspection": identifier,
                                  "appPaths": [str(shared)], "source": "native-app-smoke"})
                check(code == 400, "a shared location with matching-application evidence entered a review")
            check(all(path.read_bytes() == data for path, data in expected.items()), "shared inspection changed fixture contents")
            result["checks"].append("named the other installation for preferences, container and browser registration; all three remained kept")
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
            owner["safeToRemove"] = True
        else:
            print("Owned helper is still draining; retained fixture at " + str(scratch))
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--check-configuration-references", action="store_true")
    parser.add_argument("--check-other-installations", action="store_true")
    parser.add_argument("--check-protected-locations", action="store_true")
    arguments = parser.parse_args()
    engine = arguments.engine.resolve(strict=True)
    check(engine.is_file() and os.access(engine, os.X_OK), "engine must be an executable file")
    run(engine, arguments.output, arguments.check_configuration_references, arguments.check_other_installations, arguments.check_protected_locations)
