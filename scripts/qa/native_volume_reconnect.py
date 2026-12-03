"""Exercise eject and read-only replacement using two disposable macOS disk images."""

import hashlib
import os
from pathlib import Path
import plistlib
import subprocess


def check_reconnect(scratch, mount, request, settled):
    first = scratch / "original.sparseimage"
    second = scratch / "replacement.sparseimage"
    folder = mount / "Working"
    document = folder / "document.bin"

    def require(condition, message):
        if not condition:
            raise RuntimeError(message)

    def hdiutil(*arguments):
        return subprocess.check_output(["/usr/bin/hdiutil", *arguments], timeout=60)

    def attached(image):
        images = plistlib.loads(hdiutil("info", "-plist"))["images"]
        return any(Path(record["image-path"]).resolve() == image and
                   any(entity.get("mount-point") == str(mount) for entity in record["system-entities"])
                   for record in images)

    def attach(image, writable):
        require(not os.path.ismount(mount), "fixture mountpoint already in use")
        mount.mkdir(exist_ok=True)
        mode = [] if writable else ["-readonly"]
        hdiutil("attach", "-nobrowse", "-plist", "-mountpoint", str(mount), *mode, str(image))
        require(attached(image), "owned image did not mount at the requested path")

    def detach(image):
        require(attached(image), "refusing to detach an unrelated mount")
        hdiutil("detach", str(mount))
        require(not os.path.ismount(mount), "owned mount did not detach")

    def select(expected=None):
        payload = {"path": str(folder)}
        if expected:
            payload["expectedRootIdentity"] = expected
        return request("POST", "/storage/selection", payload)

    def scan(identity):
        code, _ = request("POST", "/storage/scans", {"root": str(folder), "expectedRootIdentity": identity, "full": True})
        require(code == 202, "bound scan was not admitted")
        return settled()

    def review(scan_id):
        code, plan = request("POST", "/plans", {"paths": [str(document)], "pathScanId": scan_id, "source": "ui"})
        require(code == 200 and len(plan["items"]) == 1 and plan["items"][0]["path"] == str(document),
                "review did not identify the selected fixture file")
        return plan

    def verify_stale(snapshot):
        old = snapshot["rootIdentity"]
        require(select(old)[0] == 409, "stale selection was accepted")
        state = scan(old)
        require(state["scan"].get("errorCode") == "scan-location-changed" and state["last"] == snapshot,
                "a stale location reused or displaced the saved scan")

    hashes = {}
    try:
        for image in (second, first):
            hdiutil("create", "-size", "64m", "-fs", "APFS", "-type", "SPARSE", "-volname",
                    "ebb-qa-" + image.stem, str(image))
            attach(image, writable=True)
            folder.mkdir()
            data = (image.stem.encode() + b" owned QA document\n") * 131072
            document.write_bytes(data)
            hashes[image] = hashlib.sha256(data).digest()
            if image == second:
                detach(second)

        code, selected = select()
        require(code == 200, "could not select the original disk")
        original = scan(selected["identity"])["last"]
        require(original["rootIdentity"] == selected["identity"], "original scan bound a different disk")
        plan = review(original["id"])
        require(plan["needsApproval"] and not plan["items"][0].get("blocked"), "original review was not eligible")
        detach(first)
        verify_stale(original)

        attach(second, writable=False)
        require(os.statvfs(folder).f_flag & os.ST_RDONLY, "replacement disk is not read-only")
        verify_stale(original)
        require(request("POST", "/plans/" + plan["id"] + "/approve", None)[0] == 409,
                "approval from the ejected disk was accepted")
        code, selected = select()
        require(code == 200 and selected["identity"] != original["rootIdentity"], "replacement identity missing")
        replacement = scan(selected["identity"])["last"]
        require(replacement["rootIdentity"] == selected["identity"] and replacement["id"] != original["id"],
                "fresh scan did not bind the replacement")
        require(review(replacement["id"])["items"][0].get("blocked"), "read-only file offered for removal")
        require(hashlib.sha256(document.read_bytes()).digest() == hashes[second], "replacement file changed")
        detach(second)
        attach(first, writable=False)
        require(hashlib.sha256(document.read_bytes()).digest() == hashes[first], "original file changed")
    finally:
        for image in (first, second):
            if attached(image):
                detach(image)
