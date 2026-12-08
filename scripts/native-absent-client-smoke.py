#!/usr/bin/env python3
"""Run the native Swift observation client against an owned exact helper."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


def run(helper, native):
    helper, native = helper.resolve(strict=True), native.resolve(strict=True)
    for executable in [helper, native]:
        check(executable.is_file() and os.access(executable, os.X_OK), "probe inputs must be executable files")
    root = Path(tempfile.mkdtemp(prefix="ebb-native-observation-client-")).resolve()
    identity = root.stat()
    process, safe_to_remove = None, True
    evidence = {"helperSHA256": hashlib.sha256(helper.read_bytes()).hexdigest(),
                "nativeClientSHA256": hashlib.sha256(native.read_bytes()).hexdigest()}
    try:
        home, temporary = root / "home", root / "tmp"
        home.mkdir(mode=0o700)
        temporary.mkdir(mode=0o700)
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            port = listener.getsockname()[1]
        environment = {"PATH": "/usr/bin:/bin", "TMPDIR": str(temporary), "EBB_HOME": str(home),
                       "EBB_SANDBOX": "1", "EBB_PORT": str(port)}
        with tempfile.TemporaryFile() as log:
            safe_to_remove = False
            process = subprocess.Popen([str(helper), "serve", "--port", str(port)], env=environment,
                                       cwd=root, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
            state = home / ".local" / "state" / "ebb"
            deadline, discovered = time.monotonic() + 15, False
            while time.monotonic() < deadline:
                check(process.poll() is None, "owned helper exited during discovery")
                try:
                    record = json.loads((state / "server.json").read_text())
                    discovered = (record.get("pid") == process.pid and record.get("port") == port
                                  and (state / "ui-token").is_file())
                    if discovered:
                        break
                except (FileNotFoundError, json.JSONDecodeError):
                    pass
                time.sleep(0.05)
            check(discovered, "owned helper did not publish its own discovery record")
            completed = subprocess.run([str(native), "--app-observation"], env=environment, cwd=root,
                                       stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=210)
            check(completed.returncode == 0, "native observation client failed: " + (completed.stderr + completed.stdout)[-4096:])
            check("Swift observation models/client" in completed.stdout, "native client completion evidence missing")
            check(not (state / "last.json").exists(), "private native observation created a global scan")
            evidence.update(nativeClientChecks=completed.stdout.strip().splitlines(), globalScanCreated=False,
                            nativeAppLaunchedOrRegistered=False)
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
                  == (identity.st_dev, identity.st_ino, os.getuid()), "owned fixture identity changed")
            shutil.rmtree(root)
            evidence["fixtureRemovedAfterOwnersExit"] = True
    return evidence


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("helper", type=Path)
    parser.add_argument("native_client", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    evidence = run(args.helper, args.native_client)
    if args.output:
        args.output.write_text(json.dumps(evidence, indent=2) + "\n")
    print(json.dumps(evidence, indent=2))
