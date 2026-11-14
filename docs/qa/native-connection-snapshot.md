# Initial native connection snapshot — 0.8.26 /272

The native workspace can read its initial status, supported features and current duplicate activity in one request. The opt-in `/status?connection=1` response carries a typed `connection` object. Ordinary `/status` keeps its existing payload and refresh behavior, so the web UI does not receive an unsolicited new metadata block.

## Contract and implementation

The service uses one capability source for Health and the opt-in snapshot. The activity DTO has only running/stopped, progress and error; it has no saved-result/group field. The snapshot reads current in-memory activity. It returns before the ordinary status heartbeat can reload saved duplicate results, including when a prior window has already opened Duplicates. Ordinary status retains that cross-process reload heartbeat.

Native opening requests the opt-in status. If the object is present, its feature list (including an explicitly empty list) and activity are authoritative for that connection; the two old metadata probes are not sent. If an older server omits the object, native opening retains its Health/current-activity fallback. This fallback starts after status identifies the absence, introducing a second request stage. A malformed present object is refused rather than silently treated as a legacy server. Existing app-removal/duplicate preflight capability checks and connection ownership guards remain in place.

| Before | After | Why |
| --- | --- | --- |
| Native initial metadata uses status plus two separate probes | Opt-in response carries the same feature/activity values | Reduce requests and remove unnecessary probe dependencies for the new protocol |
| Metadata routes can delay opening after usable status is available | A complete new response needs no metadata-route response | Keep the initial state complete without an extra loading/unsupported state |
| Normal status heartbeat can reload an observed saved duplicate cache | Initial opt-in returns before that heartbeat; ordinary status retains it | Avoid unrelated saved-result work during connection |
| New protocol absence could be mistaken for an empty feature list | Missing object uses legacy fallback; present empty list stays authoritative | Preserve compatibility without incorrectly enabling features |

## Verification

The new-protocol baselines intentionally fail against the previous implementation: six native functions have four failures/ten assertions, and three server functions have two missing-contract failures. These establish an unimplemented feature contract; they are not presented as vulnerabilities or pre-existing released-app defects. Legacy/status-error/authentication checks already pass. During implementation, a further held-cache check catches the opt-in route inheriting ordinary status's saved-cache refresh. Its separate failing log and final fix are retained in [the QA record](native-connection-snapshot.json).

Five new server root functions verify opt-in-only shape, feature/activity parity, authentication, current search progress, no saved-result loading/observation and preserved ordinary cache refresh. Six new native functions cover authoritative complete/empty snapshots, no unused probes, held Health independence, legacy fallback, malformed refusal and essential status failure. The full native release suite passes **234 XCTest +149 Swift Testing functions (383 total)**. Existing layout/lifecycle checks rerun; no view source or fresh component image export changes in this wave. Full Go and web checks, generated types and production web build are recorded in JSON.

## Measured query comparison

| Native metadata path | Requests | Median | p95 | Run median range |
| --- | ---: | ---: | ---: | ---: |
| Previous parallel shape | 3 | 0.666 ms | 1.043 ms | 0.633–0.767 ms |
| Older-response two-stage fallback | 3 | 0.870 ms | 1.336 ms | 0.815–1.004 ms |
| Opt-in connection snapshot | 1 | 0.400 ms | 0.674 ms | 0.371–0.453 ms |

![Measured initial native metadata reads](../benchmarks/native-connection-comparison.png)

[Interactive median/p95 view](../benchmarks/native-connection-comparison.html). The fallback adds a sequential request stage; its pooled median is 0.203 ms above the prior shape on this current-helper fixture. This is recorded as a compatibility cost, not hidden as an improvement.


The release EbbClient benchmark runs against seven sequential owned instances of the same packaged service in a disposable Demo home with 65 preserved files and a completed scan. All three modes verify the same status fields, feature list and duplicate activity. Each instance gives every mode one untimed warm-up, then 101 samples interleaved with a rotating first mode; the final record pools 707 samples per mode. Scope is warm request/decode/field verification, not GUI process launch, engine launch, cold filesystem, render time or FPS. The compatibility mode uses the current helper's ordinary response to simulate an older response without the new object; it does not benchmark the installed legacy service. Raw samples, payload lengths, exact engine/benchmark SHA-256, compiler/build configuration and hardware are retained in [the sample record](../benchmarks/native-connection-2026-11-14.json). p95 remains a limited warm-fixture tail estimate. An exploratory run was refused when the change journal became ready during timing; preparation now waits for its native ready signal outside timing, with a ten-second bound. Full status-field equality remains enabled. RSS/leak or universal performance claims are not inferred.

Reproduce one 101-sample invocation after building the release app and benchmark, with no overlapping build/test jobs (the reported series repeats the invocation seven times and pools all samples):

```sh
rtk proxy env EBB_NATIVE_VARIANT=refined EBB_NATIVE_BUILD_JOBS=1 scripts/native-app.sh 0.8.26 272
rtk proxy swift build --package-path macos -c release --jobs 1 --product EbbBenchmark
rtk proxy python3 scripts/native-connection-benchmark.py 'dist/native-refined/ebb Refined.app/Contents/Helpers/ebb' macos/.build/release/EbbBenchmark --output /tmp/ebb-connection-samples.json
rtk proxy uv run --no-project --with matplotlib python scripts/plot-native-connection-benchmark.py /tmp/ebb-connection-samples.json --output /tmp/ebb-connection-comparison.png
```

Use the Go toolchain recorded in JSON; same checkout and no worktrees. The benchmark creates its own home, service and files, checks fixture identity/content, then terminates only that owned process and removes its fixture once it exits. It never prints the fixture token or contacts the installed daemon.

## Limits and preservation

Computer use again reports **Sky Computer Use native pipe startup failed** and **The browser access host is unavailable**. Live opening, keyboard/trackpad and perceived motion remain unverified. The new status object reduces the native metadata round trips; it does not replace EngineLauncher readiness, the filesystem engine, shared-service installation/migration or the full startup path. The older fallback remains a measured compatibility tradeoff, not a speedup claim. Installed app/service, comparison apps and private QA data remain preserved. Exact-package integration/handoff/review checks, signatures, private installer byte preservation and completed-intermediate cleanup are recorded in JSON.

The exact final helper passes native integration, foreground-process handoff and Demo service-review probes. Candidate and closed isolated-QA copy pass strict deep ad hoc signatures. The private 7 MiB installer fixture remains byte-identical. Completed SwiftPM intermediates and temporary plotting caches are removed after all jobs exit; exact hashes, bytes and free-space observations are in JSON.
