#!/usr/bin/env python3
"""Exercise native image catalog, guarded Vision and retirement against an owned helper."""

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


def run(helper, test_bundle, developer):
    helper, test_bundle, developer = (path.resolve(strict=True) for path in (helper, test_bundle, developer))
    runner = developer / "usr/bin/xctest"
    check(helper.is_file() and os.access(helper, os.X_OK), "helper must be executable")
    check(test_bundle.is_dir() and test_bundle.suffix == ".xctest" and runner.is_file(), "a built native XCTest bundle and Xcode developer directory are required")
    root = Path(tempfile.mkdtemp(prefix="ebb-native-image-catalog-", dir="/private/tmp")).resolve()
    identity = root.stat()
    process, safe_to_remove = None, True
    evidence = {"helperSHA256": hashlib.sha256(helper.read_bytes()).hexdigest(), "liveGUIExercised": False}
    try:
        home, temporary = root / "home", root / "tmp"
        home.mkdir(mode=0o700); temporary.mkdir(mode=0o700)
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0)); port = listener.getsockname()[1]
        environment = {"PATH": "/usr/bin:/bin", "TMPDIR": str(temporary), "EBB_HOME": str(home),
                       "EBB_SANDBOX": "1", "EBB_PORT": str(port)}
        with tempfile.TemporaryFile() as log:
            safe_to_remove = False
            process = subprocess.Popen([str(helper), "serve", "--port", str(port)], env=environment,
                                       cwd=root, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
            state = home / ".local/state/ebb"
            deadline, discovered = time.monotonic() + 15, False
            while time.monotonic() < deadline:
                check(process.poll() is None, "owned helper exited during discovery")
                try:
                    record = json.loads((state / "server.json").read_text())
                    discovered = (record.get("pid") == process.pid and record.get("port") == port and (state / "ui-token").is_file())
                    if discovered:
                        break
                except (FileNotFoundError, json.JSONDecodeError):
                    pass
                time.sleep(0.05)
            check(discovered, "owned helper did not publish its discovery record")
            test_environment = dict(environment, DEVELOPER_DIR=str(developer), EBB_IMAGE_CATALOG_PROBE="1")
            completed = subprocess.run([str(runner), "-XCTest", "EbbRuntimeTests.ImageCatalogIntegrationTests/testNativeCatalogPagingGuardedVisionAndRetirementAgainstOwnedHelper", str(test_bundle)],
                                       env=test_environment, cwd=root, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=150)
            output = completed.stdout + completed.stderr
            check(completed.returncode == 0, "native image catalog probe failed: " + output[-10000:])
            marker = "ok    native image catalog paging, guarded Vision, changed-file rejection and retirement"
            check(marker in output and "Executed 1 test" in output, "native image catalog completion evidence missing")
            check(not (state / "last.json").exists(), "native image catalog created a global scan")
            comparison_marker = "ok    native catalog comparison: 600 images, 599 ranked, multiple bounded Vision batches"
            check(comparison_marker in output, "bounded native comparison evidence missing")
            metrics = json.loads((home / "catalog-metrics.json").read_text())
            check(metrics.get("catalogImages") == 600 and metrics.get("comparisons") == 599 and metrics.get("ownerReleased") is True, "native comparison metrics missing")
            evidence.update(nativeCatalogChecks=[marker, comparison_marker], nativeComparisonMetrics=metrics, globalScanCreated=False, nativeAppLaunchedOrRegistered=False)
    finally:
        if process is not None:
            if process.poll() is None:
                process.terminate()
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                process.kill(); process.wait(timeout=5)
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
    parser.add_argument("test_bundle", type=Path)
    parser.add_argument("--developer", type=Path, default=Path("/Applications/Xcode-26.6.0.app/Contents/Developer"))
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    evidence = run(args.helper, args.test_bundle, args.developer)
    if args.output:
        args.output.write_text(json.dumps(evidence, indent=2) + "\n")
    print(json.dumps(evidence, indent=2))
