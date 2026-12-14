#!/usr/bin/env python3
"""Measure a prepared macOS app from process spawn through an accessible workspace."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import socket
import statistics
import struct
import subprocess
import sys
import tempfile
import time
import uuid
import zlib


SCENARIOS = {"empty": 0, "small": 4, "wide": 2400}
STATE = Path(".local/state/ebb")
APPS_ROUTES = ("apps-pages", "apps-pointer", "apps-library-tabs")
DUPLICATE_ROUTES = ("duplicates", "duplicates-pointer", "duplicates-resources")
MILESTONES = ("windowMS", "openingAccessibilityMS", "helperRecordMS",
              "workspaceAccessibilityMS", "folderMapAccessibilityMS")


def run_command(*args, **kwargs):
    return subprocess.run(args, check=True, stdout=subprocess.PIPE, **kwargs).stdout


def sha(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(128 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def fingerprint(paths):
    return {path: (sha(path), path.stat().st_mtime_ns) for path in paths}


def available_port():
    with socket.socket() as listener:
        listener.bind(("127.0.0.1", 0))
        return str(listener.getsockname()[1])


def seed_duplicate_photos(source):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    width, height = 768, 512
    row = b"\0" + b"\x0d\x6e\x64" * (width // 2) + b"\xb4\xdf\xd4" * (width // 2)
    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    photo = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
             + chunk(b"IDAT", zlib.compress(row * height, 0)) + chunk(b"IEND", b""))
    paths = [source / f"Fixture branch {index}/Sample 0000/Harbor.png" for index in range(4)]
    for path in paths:
        path.write_bytes(photo)
    return paths


def fixture_cli(helper, scratch):
    # The private desktop engine only accepts the desktop command.
    info = helper.parents[1] / "Info.plist"
    if not plistlib.loads(info.read_bytes()).get("EbbDesktopEngine"):
        return helper
    cli = scratch / "fixture-cli"
    run_command("go", "build", "-tags", "ebb_native,nethttpomithttp2", "-o", cli, "./cmd/ebb",
                cwd=Path(__file__).resolve().parents[1], timeout=180)
    return cli


def seed_fixture(home, leaves, helper, scratch, navigation_route="browse"):
    home.mkdir(mode=0o700)
    if not leaves:
        return []
    review_pages = navigation_route in ("review-pages", *APPS_ROUTES)
    source = home / (".npm" if review_pages else "Launch fixture")
    files = []
    for branch_index in range(7):
        branch = source / f"Fixture branch {branch_index}"
        branch.mkdir(parents=True)
        for leaf_index in range(leaves):
            leaf = branch / f"Sample {leaf_index:04}"
            leaf.mkdir()
            file = leaf / "sample.txt"
            file.write_bytes(f"ebb launch fixture {branch_index} {leaf_index}\n".encode())
            files.append(file)

    growth_file = files[-1]
    if navigation_route in ("browse-list", "browse-list-scroll"):
        # Seven branch folders and these files fit exactly in the first directory response.
        for index in range(1993):
            file = source / f"Recording {index:04}.txt"
            file.write_text(f"ebb list fixture {index}\n")
            files.append(file)

    app_metadata = []
    if navigation_route == "apps-library-tabs":
        # The retained Library watch needs every requested sandbox root to exist.
        for directory in ("Desktop", "Downloads"):
            (home / directory).mkdir()
    if review_pages:
        growth_file = source / "_npx" / "fixture.bin"
        growth_file.parent.mkdir()
        growth_file.touch()
        files.append(growth_file)
        for index in range(128):
            name = f"Harbor {index:03}"
            info = home / "Applications" / (name + ".app") / "Contents" / "Info.plist"
            info.parent.mkdir(parents=True)
            info.write_bytes(plistlib.dumps({"CFBundleIdentifier": f"com.example.harbor.app{index}",
                                             "CFBundleName": name, "CFBundlePackageType": "APPL",
                                             "CFBundleShortVersionString": "1.0.0"}))
            app_metadata.append(info)
    photos = seed_duplicate_photos(source) if navigation_route in DUPLICATE_ROUTES else []
    files.extend(photos)
    environment = dict(os.environ, EBB_HOME=str(home), EBB_SANDBOX="1", TMPDIR=str(scratch))

    def scan():
        result = json.loads(run_command(
            helper, "--json", "scan", source, "--full", stderr=subprocess.DEVNULL, timeout=120,
            env=environment,
        ))
        if result["meta"]["files"] != len(files) or result["problems"] != 0:
            raise RuntimeError("saved fixture did not include all generated files")
        return result["meta"]["id"]

    previous = scan()
    with growth_file.open("wb") as growth:
        block = b"ebb launch history fixture\n".ljust(1024 * 1024, b" ")
        for _ in range(104 if review_pages else 12):
            growth.write(block)
    # The helper's history ID has one-second precision. Space the fixture
    # scans so they cannot replace one another in the history store.
    time.sleep(1.05)
    if scan() == previous:
        raise RuntimeError("second fixture scan did not produce a new snapshot")
    state = home / STATE
    history = list((state / "snapshots").glob("*.snap"))
    if len(history) != 2:
        raise RuntimeError("expected two comparable saved snapshots")
    saved = [state / "last.json", state / "last.tree", *history]
    if photos:
        result = json.loads(run_command(helper, "--json", "dupes", source, "--min", "1MiB", env=environment, timeout=120))
        groups = result.get("groups") or []
        copies = groups[0]["copies"] if len(groups) == 1 else []
        if (result.get("verification") != "stable-files-v1" or len(copies) != len(photos)
                or not all(copy.get("stamp") for copy in copies)
                or {copy["path"] for copy in copies} != {str(path) for path in photos}):
            raise RuntimeError("saved duplicates did not verify the four generated photos")
        saved.append(state / "duplicates.json")
    return files + app_metadata + saved


def distribution(values):
    return {"observed": len(values), "median": statistics.median(values),
            "min": min(values), "max": max(values)}


def sample_summary(samples):
    return {
        metric: distribution(values)
        for metric in MILESTONES
        if (values := [sample[metric] for sample in samples if metric in sample])
    }


def app_timing_summary(samples):
    phases = (
        ("initialization", None, "appInitialized"),
        ("processToEntry", None, "entryPoint"),
        ("entryToAppInit", "entryPoint", "appInitialized"),
        ("mountOpening", "appInitialized", "openingAppeared"),
        ("startConnection", "appInitialized", "connectionStarted"),
        ("connectEngine", "connectionStarted", "engineConnected"),
        ("fetchAndDecodeStatus", "engineConnected", "statusDecoded"),
        ("publishConnection", "statusDecoded", "connectionReady"),
        ("mountWorkspace", "connectionReady", "workspaceAppeared"),
        ("mountFolderMap", "workspaceAppeared", "folderMapAppeared"),
        ("startOverviewReads", "connectionReady", "overviewReadsStarted"),
        ("readFolderMap", "overviewReadsStarted", "folderMapReceived"),
        ("publishFolderMap", "folderMapReceived", "folderMapReady"),
        ("mountPublishedFolderMap", "folderMapReady", "folderMapAppeared"),
    )
    timings = [sample["appTimingMS"] for sample in samples]
    return {
        phase: distribution([timing[end] - (timing[start] if start is not None else 0) for timing in timings])
        for phase, start, end in phases if end in timings[0] and (start is None or start in timings[0])
    }


def resource_summary(samples, phase):
    observations = [sample[phase] for sample in samples]
    if phase == "navigationResources":
        observations = [
            [points[0], *(checkpoint["processes"] for checkpoint in sample["navigationCheckpoints"]), points[-1]]
            for sample, points in zip(samples, observations)
        ]
    timebases = [sample["cpuTimebase"] for sample in samples]
    summary = {"elapsedSeconds": distribution([(run[-1]["ms"] - run[0]["ms"]) / 1000 for run in observations])}
    for process in ("desktop", "helper"):
        runs = [[point[process] for point in run] for run in observations]

        def deltas(key):
            values = [run[-1][key] - run[0][key] for run in runs]
            if min(values) < 0:
                raise RuntimeError(f"{process} {key} counter decreased")
            return values

        cpu_ms = [
            ticks * timebase["numerator"] / (timebase["denominator"] * 1_000_000)
            for ticks, timebase in zip(deltas("cpuTicks"), timebases)
        ]
        summary[process] = {
            "cpuMS": distribution(cpu_ms),
            "medianResidentBytes": distribution([statistics.median(point["residentBytes"] for point in run) for run in runs]),
            "maxSampledResidentBytes": distribution([max(point["residentBytes"] for point in run) for run in runs]),
            "medianFootprintBytes": distribution([statistics.median(point["footprintBytes"] for point in run) for run in runs]),
            "lifetimePeakFootprintBytes": distribution([run[-1]["lifetimePeakFootprintBytes"] for run in runs]),
            "packageIdleWakeups": distribution(deltas("packageIdleWakeups")),
            "interruptWakeups": distribution(deltas("interruptWakeups")),
            "diskBytesRead": distribution(deltas("diskBytesRead")),
            "diskBytesWritten": distribution(deltas("diskBytesWritten")),
        }
        if "openDescriptors" in runs[0][0]:
            for count in ("openDescriptors", "threadCount"):
                summary[process][count] = distribution([point[count] for run in runs for point in run])
    return summary


def stage_app(app, scratch, bundle_id, scenarios):
    fixture_app = scratch / (bundle_id + ".app")
    run_command("/usr/bin/codesign", "--verify", "--deep", "--strict", app)
    # Retired comparison apps may use transparent filesystem compression.
    run_command("/usr/bin/ditto", "--nohfsCompression", "--nopreserveHFSCompression", app, fixture_app)
    info = fixture_app / "Contents/Info.plist"
    metadata = plistlib.loads(info.read_bytes())
    info.write_bytes(plistlib.dumps(dict(metadata, CFBundleIdentifier=bundle_id)))
    run_command("/usr/bin/codesign", "--force", "--sign", "-", fixture_app)
    run_command("/usr/bin/codesign", "--verify", "--deep", "--strict", fixture_app)
    helper = Path("Contents/Helpers/ebb")
    if sha(fixture_app / helper) != sha(app / helper):
        raise RuntimeError("isolated app helper differs from the prepared helper")
    return fixture_app, {
        "version": metadata["CFBundleShortVersionString"], "build": metadata["CFBundleVersion"],
        "scenarios": {
            scenario: {"files": SCENARIOS[scenario] * 7, "historySnapshots": 0 if scenario == "empty" else 2, "samples": []}
            for scenario in scenarios
        },
    }


def remove_staged_app_data(bundle_ids):
    """Retire the per-app data macOS creates outside a probe's temporary home."""
    for bundle_id in bundle_ids:
        if not re.fullmatch(r"com\.doguyilmaz\.ebb\.(launchqa|allocationqa)\.[0-9a-f]{32}", bundle_id):
            raise ValueError(f"Unexpected benchmark bundle identifier: {bundle_id}")
    processes = subprocess.check_output(["/bin/ps", "-Aww", "-o", "comm="], text=True).splitlines()
    library = Path.home() / "Library"
    # AppKit writes restoration data here even when the fixture overrides TMPDIR.
    system_temp = Path(subprocess.check_output(["/usr/bin/getconf", "DARWIN_USER_TEMP_DIR"], text=True).strip())
    if not system_temp.is_absolute():
        raise ValueError("macOS did not return an absolute user temporary directory")
    for bundle_id in bundle_ids:
        suffix = f"/{bundle_id}.app/Contents/MacOS/EbbDesktop"
        if any(path.endswith(suffix) for path in processes):
            print(f"Preserving data for the running benchmark copy {bundle_id}", file=sys.stderr)
            continue
        preferences = library / "Preferences" / (bundle_id + ".plist")
        if not preferences.is_symlink():
            subprocess.run(["/usr/bin/defaults", "delete", bundle_id], capture_output=True, check=False)
            preferences.unlink(missing_ok=True)
        for cache in (library / "Caches" / bundle_id, library / "HTTPStorages" / bundle_id,
                      system_temp / (bundle_id + ".savedState")):
            if not cache.is_symlink() and cache.is_dir():
                shutil.rmtree(cache)


def measure(apps, runs, scenarios=tuple(SCENARIOS), idle_seconds=0, navigation_cycles=0, timed_apps=0,
            without_accessibility=False, navigation_route="browse", observe_window=False, window_idle=False):
    expected_navigation = ["Browse", "Storage"] * navigation_cycles
    if navigation_cycles and navigation_route in DUPLICATE_ROUTES:
        expected_navigation = ["Duplicates", "Read kept preview", "Read comparison preview",
                               "Compare copy", "Read alternate preview", "Storage"]
        expected_navigation += ["Duplicates", "Compare copy", "Storage"] * (navigation_cycles - 1)
        if navigation_route == "duplicates-pointer":
            expected_navigation = ["Duplicates", "Storage", *expected_navigation]
    elif navigation_route == "apps-library-tabs":
        expected_navigation = ["Apps", "Updates", "Library", "Storage"] * navigation_cycles
    elif navigation_route in APPS_ROUTES:
        expected_navigation = ["Apps", "Updates", "Storage", "Return to Updates", "Left behind",
                               "Storage", "Return to Left behind", "Library", "Storage"] * navigation_cycles
    elif navigation_route == "review-pages":
        expected_navigation = ["Clean up", "Apps", "Storage"] * navigation_cycles
    elif navigation_cycles and navigation_route == "browse-pointer":
        rectangle_actions = [f"{mode} {action}" for mode in ("Blocks", "Columns")
                             for action in ("mode", "hover", "enter folder", "parent")]
        expected_navigation = ["Browse", *rectangle_actions, "Storage"] * navigation_cycles
    with tempfile.TemporaryDirectory(prefix="ebb-launch-benchmark-") as directory:
        scratch = Path(directory).resolve()
        bundle_ids = [f"com.doguyilmaz.ebb.launchqa.{uuid.uuid4().hex}" for _ in apps]
        timing_mode = "app-timing"
        if without_accessibility:
            timing_mode = "app-timing-window" if observe_window else "app-timing-only"
        probe = scratch / "launch-probe"
        scripts = Path(__file__).parent
        run_command("/usr/bin/xcrun", "swiftc", "-parse-as-library", "-O",
                    scripts / "native-launch-probe.swift", scripts / "native-navigation-probe.swift",
                    scripts / "qa/native-window-frames.swift", scripts / "qa/native-fixture-engine.swift", "-o", probe, timeout=120)
        if not without_accessibility:
            run_command(probe, "check-foreground", timeout=10)

        staged = [stage_app(app, scratch, bundle_id, scenarios) for app, bundle_id in zip(apps, bundle_ids)]
        timed_copies = {app for app, _ in staged[:timed_apps]}
        helper = staged[0][0] / "Contents/Helpers/ebb"

        if any(SCENARIOS[name] for name in scenarios):
            helper = fixture_cli(helper, scratch)
        homes = {scenario: scratch / scenario for scenario in SCENARIOS}
        baseline = {}
        for scenario in scenarios:
            baseline.update(fingerprint(seed_fixture(homes[scenario], SCENARIOS[scenario], helper, scratch, navigation_route)))
            if navigation_route in ("review-pages", *APPS_ROUTES):
                for _, build in staged:
                    build["scenarios"][scenario].update(files=SCENARIOS[scenario] * 7 + 1, libraryApps=128)
            if navigation_route in ("browse-list", "browse-list-scroll"):
                for _, build in staged:
                    build["scenarios"][scenario]["files"] += 1993
                    build["scenarios"][scenario]["rootEntries"] = 2000
            if navigation_route in DUPLICATE_ROUTES:
                for _, build in staged:
                    build["scenarios"][scenario]["files"] += 4

        try:
            for index in range(runs + 1):
                shift = index % len(scenarios)
                for scenario in scenarios[shift:] + scenarios[:shift]:
                    home = homes[scenario]
                    mode = "empty" if scenario == "empty" else "saved"
                    order = staged if index % 2 == 0 else reversed(staged)
                    for fixture_app, build in order:
                        probe_options = (timing_mode,) if fixture_app in timed_copies else ()
                        if navigation_route != "browse":
                            probe_options = (navigation_route,)
                        if window_idle:
                            probe_options = ("window-idle",)
                        sample = json.loads(run_command(probe, fixture_app, home, available_port(), mode, scratch,
                                                        str(idle_seconds), str(navigation_cycles), *probe_options))
                        if idle_seconds and len(sample.get("idle", [])) != idle_seconds + 1:
                            raise RuntimeError("incomplete idle observations")
                        if window_idle and (any(len(sample.get(phase, [])) != idle_seconds + 1
                                               for phase in ("minimizedIdle", "closedIdle"))
                                            or "reopenedWorkspaceMS" not in sample or "reopenedResources" not in sample):
                            raise RuntimeError("incomplete minimized, closed or reopened workspace observations")
                        if navigation_route == "duplicates-resources":
                            completed_navigation = sample.get("backgroundNavigation", [])
                        else:
                            completed_navigation = [point["destination"] for point in sample.get("navigation", [])]
                        if completed_navigation != expected_navigation:
                            raise RuntimeError("incomplete navigation observations")
                        if navigation_route == "browse-list-scroll":
                            positions = [step.get("wheelPositions") for step in sample["navigation"]
                                         if step["destination"] == "Browse"]
                            if (not positions or any(pos is None or not 0 <= pos["before"] < pos["after"] <= 1
                                                     for pos in positions) or positions[0]["before"] != 0):
                                raise RuntimeError("incomplete file list scroll observations")
                        if navigation_cycles and len(sample.get("navigationResources", [])) != 2:
                            raise RuntimeError("incomplete resource observations during navigation")
                        if [point["cyclesCompleted"] for point in sample.get("navigationCheckpoints", [])] != list(range(1, navigation_cycles + 1)):
                            raise RuntimeError("missing or out-of-order navigation resource checkpoints")
                        if idle_seconds and navigation_cycles and len(sample.get("afterNavigationIdle", [])) != idle_seconds + 1:
                            raise RuntimeError("incomplete idle observations after navigation")
                        result = build["scenarios"][scenario]
                        if index == 0:
                            result["warmup"] = sample
                        else:
                            result["samples"].append(sample)
                        if without_accessibility:
                            milestone = f"workspace mounted {sample['appTimingMS']['workspaceAppeared']:.1f} ms"
                        elif navigation_route == "duplicates-resources":
                            milestone = f"workspace {sample['workspaceAccessibilityMS']:.1f} ms"
                        else:
                            milestone = (f"window {sample['windowMS']:.1f} ms, "
                                         f"workspace {sample['workspaceAccessibilityMS']:.1f} ms")
                        print(f"{build['build']} {scenario} {'warmup' if index == 0 else index} {milestone}",
                              file=sys.stderr, flush=True)
            if fingerprint(baseline) != baseline:
                raise RuntimeError("launch changed a generated file or saved snapshot")
            if "empty" in scenarios and (homes["empty"] / STATE / "last.json").exists():
                raise RuntimeError("opening the empty home created a scan")
            for _, build in staged:
                for result in build["scenarios"].values():
                    result["summary"] = sample_summary(result["samples"])
                    if "appTimingMS" in result["samples"][0]:
                        result["appTimingSummaryMS"] = app_timing_summary(result["samples"])
                    if idle_seconds:
                        result["idleSummary"] = resource_summary(result["samples"], "idle")
                        if window_idle:
                            for phase in ("minimizedIdle", "closedIdle"):
                                result[phase + "Summary"] = resource_summary(result["samples"], phase)
                            result["reopenedWorkspaceSummaryMS"] = distribution(
                                [sample["reopenedWorkspaceMS"] for sample in result["samples"]])
                        if navigation_cycles:
                            result["afterNavigationIdleSummary"] = resource_summary(result["samples"], "afterNavigationIdle")
                    if navigation_cycles:
                        result["navigationResourceSummary"] = resource_summary(result["samples"], "navigationResources")
        finally:
            remove_staged_app_data(bundle_ids)

    return {
        "machine": run_command("/usr/sbin/sysctl", "-n", "hw.model").decode().strip(),
        "macOS": run_command("/usr/bin/sw_vers", "-productVersion").decode().strip(),
        "launch": "fresh app and helper processes with warm OS caches",
        "accessibilityPolling": not without_accessibility,
        "windowServerPolling": not without_accessibility or observe_window,
        "sourceFingerprintChecked": True, "helperExitedAfterEachQuit": True,
        "idleSampling": {
            "seconds": idle_seconds,
            "settleSeconds": 3,
            "intervalSeconds": 1,
            "anchor": "helper record observed after at least three seconds" if without_accessibility else "accessibility milestone",
            **({"windowStates": ["visible", "minimized", "closed"], "menuBarEnabled": True,
                "appAndHelperIdentityPreservedThroughReopen": True} if window_idle else {}),
        } if idle_seconds else None,
        **({"navigationCycles": navigation_cycles, "navigationRoute": navigation_route} if navigation_cycles else {}),
        "builds": [build for _, build in staged],
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("--against", type=Path, help="alternate with a second prepared app using the same saved fixtures")
    parser.add_argument("--runs", type=int, default=5, help="measured launches per scenario after one warm-up")
    parser.add_argument("--scenario", choices=SCENARIOS, action="append", help="choose a fixture, repeat for more (default: all)")
    parser.add_argument("--idle-seconds", type=int, default=0,
                        help="sample both processes after startup and again after any requested navigation")
    parser.add_argument("--window-idle", action="store_true",
                        help="sample minimized and closed idle, then reopen the saved workspace in the same process")
    parser.add_argument("--navigation-cycles", type=int, default=0, help="verified round trips from Storage per launch")
    parser.add_argument("--navigation-route", choices=("browse", "browse-list", "browse-list-scroll", "browse-pointer", "review-pages", *APPS_ROUTES, *DUPLICATE_ROUTES), default="browse",
                        help="capture workspace navigation; browse-list clicks between Storage and a 2,000-entry directory; browse-list-scroll also scrolls it and verifies the restored position; apps-library-tabs returns directly from Updates to a fully observed Library; apps-pointer also leaves Apps; duplicates-pointer clicks the sidebar before and after opening photos; duplicates-resources skips capture and activation")
    timing = parser.add_mutually_exclusive_group()
    timing.add_argument("--app-timing", action="store_const", const=1, dest="timed_apps",
                        help="record in-process startup phases for the first app")
    timing.add_argument("--app-timing-both", action="store_const", const=2, dest="timed_apps",
                        help="record in-process startup phases for both prepared apps")
    parser.add_argument("--without-accessibility", action="store_true",
                        help="use in-process startup timing without polling Accessibility or window state")
    parser.add_argument("--observe-window", action="store_true",
                        help="in timing-only mode, also record on-screen window bounds without Accessibility queries")
    args = parser.parse_args()
    if args.runs < 1:
        parser.error("--runs must be at least one")
    if args.idle_seconds < 0:
        parser.error("--idle-seconds must be nonnegative")
    if not shutil.which("xcrun"):
        parser.error("the macOS Swift toolchain is required")
    apps = [path.resolve(strict=True) for path in [args.app, args.against] if path is not None]
    scenarios = tuple(dict.fromkeys(args.scenario)) if args.scenario else tuple(SCENARIOS)
    if not 0 <= args.navigation_cycles <= 20:
        parser.error("--navigation-cycles must be between zero and 20")
    if args.navigation_cycles and "empty" in scenarios:
        parser.error("navigation requires saved --scenario small or wide")
    if args.navigation_route != "browse" and not args.navigation_cycles:
        parser.error("the selected route requires --navigation-cycles")
    timed_apps = args.timed_apps or 0
    if timed_apps > len(apps):
        parser.error("--app-timing-both requires --against")
    if args.navigation_cycles and timed_apps:
        parser.error("in-process startup timing requires direct process launch, without --navigation-cycles")
    if args.without_accessibility and timed_apps != len(apps):
        parser.error("--without-accessibility requires in-process timing for all apps")
    if args.observe_window and not args.without_accessibility:
        parser.error("--observe-window requires --without-accessibility")
    if args.window_idle and (not args.idle_seconds or "empty" in scenarios or args.navigation_cycles or timed_apps):
        parser.error("--window-idle requires --idle-seconds and a saved scenario, without navigation or startup stages")
    print(json.dumps(measure(apps, args.runs, scenarios, args.idle_seconds, args.navigation_cycles, timed_apps,
                             args.without_accessibility, args.navigation_route, args.observe_window, args.window_idle), indent=2))
