#!/usr/bin/env python3
"""Compare initial native metadata fetches using one owned engine and temporary home."""
import argparse
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import shutil
import statistics
import subprocess
import sys
import tempfile
import time
from urllib.request import Request, urlopen


def check(condition, message):
    if not condition:
        raise RuntimeError(message)


def get(base, token, path):
    request = Request(base + path, headers={"Authorization": "Bearer " + token})
    with urlopen(request, timeout=5) as response:
        raw = response.read()
        check(response.status == 200, "Owned fixture metadata request failed")
        return json.loads(raw), len(raw)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", type=Path)
    parser.add_argument("benchmark", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    engine = args.engine.resolve(strict=True); benchmark = args.benchmark.resolve(strict=True)
    check(all(path.is_file() and os.access(path, os.X_OK) for path in (engine, benchmark)), "Both binaries must be executable")
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location("owned_handoff_fixture", Path(__file__).with_name("native-handoff-smoke.py"))
    harness = importlib.util.module_from_spec(spec); spec.loader.exec_module(harness)
    scratch = Path(tempfile.mkdtemp(prefix="ebb-connection-benchmark-"))
    home = scratch / "home"; home.mkdir(mode=0o700)
    documents = home / "Documents"; documents.mkdir()
    for index in range(64):
        (documents / f"record-{index}.txt").write_bytes(b"owned benchmark fixture\n" * 32)
    (documents / "large.bin").write_bytes(b"b" * (2 << 20))
    preserved = {path: hashlib.sha256(path.read_bytes()).hexdigest() for path in documents.iterdir()}
    port = harness.free_port()
    environment = {"HOME": str(home), "EBB_HOME": str(home), "EBB_SANDBOX": "1", "EBB_PORT": str(port), "TMPDIR": str(scratch), "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8"}
    process = None
    try:
        with tempfile.TemporaryFile() as log:
            process = subprocess.Popen([str(engine), "serve", "--port", str(port)], env=environment, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
            state = home / ".local/state/ebb"; record = state / "server.json"
            deadline = time.monotonic() + 10
            while time.monotonic() < deadline:
                check(process.poll() is None, "Owned engine exited during startup")
                if record.exists():
                    identity = json.loads(record.read_text())
                    if identity.get("pid") == process.pid and identity.get("port") == port:
                        break
                time.sleep(0.05)
            else:
                raise RuntimeError("Owned engine did not publish its fixture identity")
            token_file = state / "ui-token"; token = token_file.read_text().strip()
            base = f"http://127.0.0.1:{port}/api/v1"
            status, ordinary_bytes = get(base, token, "/status")
            check(status["sandboxed"] and Path(status["defaultRoot"]).resolve() == home.resolve(), "Refusing a non-fixture engine")
            completed = harness.scan(base, token, home)
            # A full scan may finish while its FSEvents history replay is still
            # becoming ready. This is untimed fixture preparation, not ignored data.
            deadline = time.monotonic() + 10
            while time.monotonic() < deadline:
                status, ordinary_bytes = get(base, token, "/status")
                check(not status["scan"]["running"] and status.get("last", {}).get("id") == completed["id"], "Fixture scan changed during journal preparation")
                if status.get("changes") is not None and status["changes"].get("ready") is True:
                    break
                time.sleep(0.02)
            else:
                raise RuntimeError("Fixture change journal did not become ready")
            _, health_bytes = get(base, token, "/health")
            _, activity_bytes = get(base, token, "/duplicates/current")
            combined, combined_bytes = get(base, token, "/status?connection=1")
            check("connection" not in status and combined.get("connection") is not None, "Packaged snapshot contract missing")
            run = subprocess.run([str(benchmark), "--connection-benchmark", base, str(token_file)], env=environment, capture_output=True, text=True, timeout=40)
            if run.returncode != 0:
                after, _ = get(base, token, "/status")
                print("Journal diagnostic: " + json.dumps({"before": combined.get("changes"), "after": after.get("changes")}), flush=True)
            check(run.returncode == 0, "Native benchmark failed: " + run.stderr.strip())
            result = json.loads(run.stdout)
            for mode in result["modes"]:
                samples = sorted(mode["milliseconds"])
                mode["medianMs"] = statistics.median(samples)
                mode["p95Ms"] = samples[int(0.95 * (len(samples) - 1))]
                mode["jsonPayloadBytesPerFetch"] = combined_bytes if mode["requestsPerFetch"] == 1 else ordinary_bytes + health_bytes + activity_bytes
            check(all(path.is_file() and hashlib.sha256(path.read_bytes()).hexdigest() == digest for path, digest in preserved.items()), "Read benchmark changed fixture content")
            result.update({
                "recordedAtUTC": datetime.now(timezone.utc).isoformat(),
                "scope": "Warm EbbClient/URLSession query+decode+field verification only; not app launch, cold filesystem, rendering or FPS",
                "fixtureFiles": len(preserved),
                "completedScanFiles": completed.get("files"),
                "engineSHA256": hashlib.sha256(engine.read_bytes()).hexdigest(),
                "benchmarkSHA256": hashlib.sha256(benchmark.read_bytes()).hexdigest(),
                "order": "Three modes interleaved with rotating first mode; one untimed warm-up each",
                "journalPreparation": "Untimed, bounded wait for the native change journal ready signal after full scan; all status fields remain verified during measurement",
                "p95Definition": "Sorted sample at floor(0.95 * (N - 1)); 101 samples give only a coarse tail",
                "legacyTwoStageMeaning": "Current helper ordinary status simulates an older response without connection metadata; not a benchmark of the installed legacy service",
                "buildConfiguration": "EbbBenchmark: normal SwiftPM release --jobs 1; engine: optimized packaged Go helper",
                "swiftVersion": subprocess.check_output(["swift", "--version"], text=True).strip(),
                "hardware": {
                    "cpu": subprocess.check_output(["/usr/sbin/sysctl", "-n", "machdep.cpu.brand_string"], text=True).strip(),
                    "logicalCPUs": int(subprocess.check_output(["/usr/sbin/sysctl", "-n", "hw.logicalcpu"], text=True)),
                    "memoryBytes": int(subprocess.check_output(["/usr/sbin/sysctl", "-n", "hw.memsize"], text=True)),
                    "macOS": subprocess.check_output(["/usr/bin/sw_vers", "-productVersion"], text=True).strip(),
                },
                "fixtureContentPreserved": True,
            })
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(json.dumps(result, indent=2) + "\n")
            for mode in result["modes"]:
                print(f"{mode['kind']}: median {mode['medianMs']:.3f} ms, p95 {mode['p95Ms']:.3f} ms, {mode['requestsPerFetch']} requests")
    finally:
        if process is not None and process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                pass
        if process is None or process.poll() is not None:
            shutil.rmtree(scratch)
        else:
            print("Owned fixture is still draining; retained at " + str(scratch))


if __name__ == "__main__":
    main()
