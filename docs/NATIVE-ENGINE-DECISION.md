# Native engine decision — 0.3.0

The desktop stays SwiftUI/AppKit, with Core Animation maps, native tables, file dialogs, application icons, running-app notifications and deliberate quit requests. The existing service keeps the filesystem/tree/cleanup core for this release. That core already calls macOS C bulk filesystem APIs and Objective-C Trash APIs through CGO. A second full engine is not justified by the measurements below.

![Recorded native benchmark comparison](benchmarks/native-comparison.png)

## Measured comparison

Apple M2 Pro, 10 logical CPUs, 32 GiB RAM, macOS 26.7.1. Swift release and normal optimized Go builds. Warm local APFS fixture; seven enumeration/metadata samples and 101 API samples after warm-up. Raw samples, hardware, compiler versions, correctness totals and exclusions: [benchmark JSON](benchmarks/native-2026-11-13.json).

| Work | Median | p95 |
| --- | ---: | ---: |
| Go + production C reader, serial metadata enumeration | 46.767 ms | 50.089 ms |
| Swift + **the same C source**, serial metadata enumeration | 42.326 ms | 44.440 ms |
| Go generic reader, serial metadata enumeration | 68.378 ms | 69.262 ms |
| Go + C, full tree, 1 worker | 44.024 ms | 48.792 ms |
| Go + C, full tree, 8 workers | 24.664 ms | 26.146 ms |
| Go generic reader, full tree, 8 workers | 27.436 ms | 28.594 ms |
| In-process Go tree query + response verification | 0.066 ms | 0.091 ms |
| Loopback API, Go client, query + decode + verification | 0.491 ms | 0.759 ms |
| Native EbbClient / URLSession, same API and response | 1.333 ms | 4.551 ms |
| Swift JSON decode + verification only | 0.721 ms | 1.089 ms |
| 64 binary Info.plist files via `plutil` processes | 222.769 ms | 227.590 ms |
| Same 64 files via Foundation in process | 1.442 ms | 1.635 ms |

The raw readers agree on 24,240 regular-file entries, 242 directories, one symlink, 74,711,040 allocated bytes, 5,067,924,960 logical bytes and the metadata digest. The fixture includes hard links and sparse lengths. Full-tree allocation is 73,728,000 bytes because hard-link blocks are counted once; its file count includes the symlink. These are different accounting contracts, not a reader mismatch.

The Swift enumeration candidate does **not** build a tree, resolve unique/clone accounting, run detectors, persist snapshots or implement cleanup guards. Its serial result is about 9.5% faster on this fixture than serial Go enumeration; an earlier run was nearly tied. The existing 8-worker tree path is faster than either serial enumerator. This does not demonstrate that replacing the complete engine in Swift would improve the product.

The 26,486-byte tree API response costs about 1.3 ms median through the actual native client. This excludes rendering and cold startup. It does not prove frame smoothness, but it identifies the map clearing/rebuilding behavior as a more useful immediate target than replacing HTTP. Native folder snapshots already avoid repeated requests on cached navigation.

Foundation removes a measured first-inventory bottleneck: approximately 154x less time for this 64-file metadata batch. `plist.Strings` now parses XML and binary dictionaries through Foundation and returns only requested top-level strings. Date/data/nested/non-string values are preserved as ignored values, matching the old contract. The portable/mock fallback remains. Individual inputs are bounded at 16 MiB and cancellation is checked around the native call. This speedup applies to uncached metadata extraction, not to the entire application or every scan.

## Shared engine path

1. Keep `/api/v1` and its bearer authentication, loopback/Host checks, web pairing, SSE events, plan approvals, receipts and restore behavior as the stable service boundary. Desktop and web continue to use the same results and guards.
2. Maintain a single implementation of the low-level filesystem parser. `CEbbFilesystem` compiles the production `internal/walk/bulk_darwin.c` source for the Swift measurement target; it does not fork the parser. The candidate is not linked into the desktop UI or used to bypass the service.
3. Move additional operations only after the same input, metadata, accounting, cancellation and error contracts pass on both paths. Next candidates are bounded native bundle metadata and snapshot/tree queries if real traces show their cost matters. Foundation bundle metadata is the measured change shipped here.
4. A future in-process or XPC Swift service must preserve device/inode checks, symlink and cloud protections, hard-link/clone accounting, bounded concurrency, mount boundaries, scan cancellation and all cleanup/undo receipts. Use fixed-width C ABI values and explicit ownership; do not expose Swift object pointers across the shared boundary.
5. The hosted web UI can use that future service without installing the desktop interface. A local headless engine/agent is still required to access the Mac filesystem; a browser cannot inherit native filesystem permissions. The current standalone engine/background-service architecture already supplies this separation. No second remote deletion interface is introduced.

## Application removal contract

`app` can now be an exact installed application path. Optional `appPaths` chooses exact related items; an explicit empty array stays empty. Old requests that omit it keep their full-application behavior. `/health` advertises `selective-app-removal-v1`; the native client checks it again before submitting a selected-file plan, so an older shared engine cannot silently widen the selection. Ambiguous bundle IDs/names ask for an exact path. Shared and group-container data remains manual/kept. Native UI groups files, supports per-item selection and exposes the plan before moving anything.

Root ownership alone no longer makes a bundle manual: macOS delete permissions are checked. An accessible root-owned bundle can use the existing reviewed Trash path. A bundle that actually requires authorization remains a Finder action. Native privileged authorization requires a separate entitlement/helper and signing design; it is not simulated by a password prompt or by running the engine as root. See Apple's [delete permission API](https://developer.apple.com/documentation/foundation/filemanager/isdeletablefile(atpath:)) and [privileged authorization requirements](https://developer.apple.com/documentation/appkit/nsworkspace/authorization).

## Interactive scan reliability

The million-file UI fixture exposed a separate startup cost: the service could wait up to one minute for an incomplete/dropped FSEvents replay before it started reading files. Interactive scans now give that optimization one second, then perform a complete scan. Gentle/background scans can wait for recovery. If the event flush is not acknowledged, its change set is not used. Regression tests cover both cases.

The C bulk reader now checks cancellation between native batches, including inside a very large directory. The UI distinguishes journal checking, file enumeration and final analysis/save. Native QA showed real counters during the stress scan and a successful stop while retaining the prior snapshot. No guessed completion percentage is shown.

## Reproduction and limits

Run `python3 scripts/native-benchmark.py --output dist/benchmarks/native.json`. It creates and removes its own fixture; it never uninstalls real apps. Tests/benchmarks are opt-in and do not add a performance threshold to normal CI. RSS is a cumulative process high watermark, not isolated per-mode allocation. Seven samples give only a coarse tail estimate. Cold whole-disk scans, FDA-restricted locations, pathological non-UTF-8 names and clone-heavy real volumes require separate profiling; no universal throughput or frame-rate claim is made here.

## Initial connection metadata — 0.8.26

The desktop now requests `/status?connection=1` to obtain status, supported features and current duplicate activity together. Ordinary web status is unchanged. The typed activity contains no saved duplicate groups, and the opt-in request skips the normal saved-duplicate refresh heartbeat. Older responses retain a two-stage metadata fallback. [Contract, verification and compatibility cost](qa/native-connection-snapshot.md).

A release EbbClient/URLSession comparison covers seven sequential owned fixture services, 101 interleaved samples per mode in each. The [raw record](benchmarks/native-connection-2026-11-14.json), [PNG](benchmarks/native-connection-comparison.png) and [interactive median/p95 view](benchmarks/native-connection-comparison.html) report warm request/decode/field verification. The native change-journal ready signal is awaited outside timing and full field equality stays enabled. This query comparison is separate from the full-tree/C/Swift engine measurements above; process launch, cold filesystem and frame timing remain unmeasured here.
