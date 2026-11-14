#!/usr/bin/env python3
"""Check the packaged review CLI in a disposable Demo home; no service changes."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("helper", type=Path)
    args = parser.parse_args()
    helper = args.helper.resolve(strict=True)
    if not helper.is_file() or not os.access(helper, os.X_OK):
        raise RuntimeError("Packaged helper is not executable")
    with tempfile.TemporaryDirectory(prefix="ebb-service-review-smoke-") as temporary:
        scratch = Path(temporary)
        home = scratch / "home"
        state = home / ".local/state/ebb"
        agents = home / "Library/LaunchAgents"
        binary = scratch / "bin"
        for directory in (state, agents, binary):
            directory.mkdir(parents=True)
        probe = scratch / "unexpected-launchctl"
        stub = binary / "launchctl"
        stub.write_text("#!/bin/sh\nprintf called > " + shlex.quote(str(probe)) + "\nexit 99\n")
        stub.chmod(0o700)
        preserved = {
            state / "service-change.json": b'{"id":"preserved","action":"restart","phase":"complete"}',
            state / "service-change-backup.json": b'{"id":"preserved-private-fixture"}',
            state / "service-wanted": b"preserved fixture marker",
            agents / "com.doguyilmaz.ebb.plist": b"preserved fixture definition",
        }
        for path, data in preserved.items():
            path.write_bytes(data)
            path.chmod(0o600)
        fingerprints = {path: hashlib.sha256(data).hexdigest() for path, data in preserved.items()}
        environment = {
            "HOME": str(home), "EBB_HOME": str(home), "EBB_SANDBOX": "1",
            "TMPDIR": str(scratch), "PATH": str(binary) + ":/usr/bin:/bin:/usr/sbin:/sbin",
        }
        candidate = subprocess.run([str(helper), "daemon", "candidate", "--json"], env=environment, capture_output=True, text=True, timeout=8, check=True)
        metadata = json.loads(candidate.stdout)
        assert re.fullmatch(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)", metadata["version"])
        for action in ("install", "restart", "uninstall", "recover"):
            result = subprocess.run([str(helper), "daemon", "review", action, "--json"], env=environment, capture_output=True, text=True, timeout=8, check=True)
            review = json.loads(result.stdout)
            assert review["action"] == action and review["available"] is False
            assert review["reason"] == "sample-workspace" and not review.get("token")
            assert not probe.exists(), "Demo review attempted a launchctl inspection"
            assert all(hashlib.sha256(path.read_bytes()).hexdigest() == digest for path, digest in fingerprints.items())
        assert not (state / "service-transition.lock").exists()
        print("ok    packaged review JSON and four Demo refusals without launchctl")
        print("ok    preserved definition, wanted marker, public journal and private recovery fixture")
        print("all packaged service review checks passed")


if __name__ == "__main__":
    main()
