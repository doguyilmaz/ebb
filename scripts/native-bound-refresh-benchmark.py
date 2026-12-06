#!/usr/bin/env python3
"""Compare selected-folder refreshes using two helpers and a generated APFS tree."""

import argparse
from contextlib import ExitStack
import hashlib
import json
import os
from pathlib import Path
import socket
import statistics
import subprocess
import tempfile
import time
from urllib.parse import urlencode
from urllib.request import Request, urlopen


def until(probe, accepts, failure):
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        result = probe()
        if accepts(result):
            return result
        time.sleep(.01)
    raise RuntimeError(failure)


def helper(stack, binary, home, physical_home=False, scan_timing=False):
    home.mkdir(exist_ok=True)
    helper_home = home
    if physical_home:
        helper_home = Path("/System/Volumes/Data") / home.relative_to("/")
        if not helper_home.is_dir() or not helper_home.samefile(home):
            raise RuntimeError("fixture home has no equivalent APFS data-volume path")
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        port = listener.getsockname()[1]
    env = os.environ | {"EBB_HOME": str(helper_home), "EBB_SANDBOX": "1"}
    if scan_timing:
        env["EBB_SCAN_TIMING"] = "1"
        log = stack.enter_context((home / "scan-timing.log").open("ab"))
    else:
        log = stack.enter_context(tempfile.TemporaryFile())
    process = subprocess.Popen([str(binary), "serve", "--port", str(port)], stdin=subprocess.DEVNULL,
                               stdout=log, stderr=log, env=env)

    def close():
        if process.poll() is None:
            process.terminate()
        try:
            process.wait(timeout=8)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(timeout=8)

    stack.callback(close)
    record = home / ".local/state/ebb/server.json"
    until(lambda: json.loads(record.read_text()) if record.exists() else {},
          lambda value: value.get("pid") == process.pid and value.get("port") == port, "owned helper did not start")
    token = record.with_name("ui-token").read_text().strip()

    def call(route, payload=None, *, method=None):
        url = f"http://127.0.0.1:{port}/api/v1/{route}"
        headers = {"Authorization": f"Bearer {token}", "Content-Type": "application/json"}
        body = None if payload is None else json.dumps(payload).encode()
        with urlopen(Request(url, headers=headers, data=body, method=method), timeout=30) as response:
            return json.load(response)

    status = call("status")
    if not status["sandboxed"] or not Path(status["defaultRoot"]).samefile(home):
        raise RuntimeError("helper scope differs from the owned fixture")
    return call, process.pid


def seed(root, folders):
    for i in range(folders):
        folder = root / f"set-{i // 240:04}" / f"project-{i % 240:03}"
        folder.mkdir(parents=True)
        (folder / "Notes.txt").touch()
    sample = root / "set-0000/project-000/render.dat"
    sample.write_bytes(b"a" * (1 << 20))
    return sample


def scan(call, selection, previous, full=False):
    started = time.perf_counter()
    call("storage/scans", {"root": selection["path"], "expectedRootIdentity": selection["identity"], "full": full})
    status = until(lambda: call("status"), lambda value: not value["scan"]["running"], "bound scan timed out")
    elapsed = (time.perf_counter() - started) * 1000
    last = status.get("last")
    if status["scan"].get("error") or not last or last["id"] == previous:
        raise RuntimeError(f"bound scan failed to publish: {status['scan']}")
    if last["rootIdentity"] != selection["identity"] or last["root"] != selection["path"]:
        raise RuntimeError("published scan did not retain the selected identity")
    return last, elapsed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--folders", type=int, default=24_000)
    parser.add_argument("--repetitions", type=int, default=5)
    parser.add_argument("--both-incremental", action="store_true",
                        help="require a live incremental refresh from both helpers")
    parser.add_argument("--physical-helper-home", action="store_true",
                        help="supply each helper's state directory through its APFS data-volume path")
    args = parser.parse_args()
    if args.folders < 32 or args.repetitions < 3:
        parser.error("use at least 32 folders and three repetitions")
    binaries = {"before": args.before.resolve(strict=True), "after": args.after.resolve(strict=True)}
    rows = {name: [] for name in binaries}
    with tempfile.TemporaryDirectory(prefix="ebb-bound-refresh-") as space, ExitStack() as stack:
        scratch = Path(space).resolve()
        root = scratch / "SampleDisk"
        sample = seed(root, args.folders)
        calls = {name: helper(stack, binary, scratch / name, args.physical_helper_home)[0] for name, binary in binaries.items()}
        selections = {name: call("storage/selection", {"path": str(root)}) for name, call in calls.items()}
        last = {name: scan(call, selections[name], None, full=True)[0] for name, call in calls.items()}
        for iteration in range(args.repetitions + 1):
            content = bytes([65 + iteration % 26]) * ((2 + iteration % 4) << 20)
            sample.write_bytes(content)
            expected_allocation = sample.stat().st_blocks * 512
            # Require native delivery before timing the saved result refresh.
            for call in calls.values():
                until(lambda: call("status").get("changes"), lambda c: c and c["ready"] and not c["lost"] and c["folders"] > 0,
                      "the local change journal did not report pending folders")
            evidence = []
            order = calls if iteration % 2 else reversed(calls)
            for position, name in enumerate(order, start=1):
                call = calls[name]
                last[name], wall = scan(call, selections[name], last[name]["id"])
                meta = last[name]
                incremental = meta.get("incremental", False)
                expected_incremental = name == "after" or args.both_incremental
                # The first replay can coalesce fixture creation into the
                # root. Keep exact result checks and require a scoped walk
                # for the measured edits after the warm-up.
                if incremental != expected_incremental or (iteration > 0 and incremental and not 0 < meta["changed"] < meta["dirs"]):
                    raise RuntimeError(f"unexpected scan mode for {name}: {meta}")
                if meta["files"] != args.folders + 1:
                    raise RuntimeError("file count disagrees with the fixture")
                child = call("children?" + urlencode({"path": str(sample.parent)}))
                changed = next((item for item in child["items"] if item["path"] == str(sample)), None)
                if not changed or changed["kind"] != "file" or changed["alloc"] != expected_allocation:
                    raise RuntimeError("rescanned file did not receive its new allocation")
                evidence.append((meta["dirs"], meta["files"], meta["scanned"], changed))
                if iteration:
                    row = {"iteration": iteration, "position": position, "wallMs": wall, "walkMs": meta["elapsed"] / 1e6,
                           "changed": meta.get("changed", 0), "incremental": incremental}
                    rows[name].append(row)
                    print(json.dumps({"variant": name, **row}), flush=True)
            if evidence[0] != evidence[1] or hashlib.sha256(sample.read_bytes()).digest() != hashlib.sha256(content).digest():
                raise RuntimeError("incremental and full saved results or fixture bytes differ")
    median = {name: {key: statistics.median(row[key] for row in samples) for key in ("wallMs", "walkMs", "changed")}
              for name, samples in rows.items()}
    args.output.write_text(json.dumps({"folders": args.folders, "bothIncremental": args.both_incremental,
                                       "physicalHelperHome": args.physical_helper_home,
                                       "runs": rows, "median": median}, indent=2) + "\n")
    print(json.dumps(median))


if __name__ == "__main__":
    main()
