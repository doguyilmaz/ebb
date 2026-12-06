# Duplicates preview resources on builds 798 and 799

The launch benchmark samples the desktop and its bundled helper before navigation, after each completed Storage round trip, immediately after navigation and once per second during settled idle. It checks both process start times throughout the run and records CPU time, physical footprint, resident memory, descriptors, threads, wakeups and disk I/O. A completed cycle requires the expected Duplicates and Storage selections and the expected comparison and preview labels.

The `duplicates-resources` route opens an isolated native window without requesting activation. It drives the same preview actions through Accessibility and records process counters without ScreenCaptureKit. The foreground `duplicates` route still requires an active, unobscured window and captures frames. The first foreground attempt stopped when Chrome came forward during a comparison. Its timings were discarded. The paired measurements included window geometry lookups. A follow-up passed two fresh three-cycle launches after the resource-only route stopped depending on those lookups. The route still verifies workspace, selection and preview labels.

The fixture has 28 text files, four byte-identical generated PNGs, two saved scans and one verified exact-copy group. Each launch opens three previews in its first cycle. Subsequent cycles revisit the same cached pair, switch between the same two comparison copies, and return to Storage. Each idle period starts after a three-second settle. The source files and saved scans are fingerprinted before and after the runs.

## Observations

The Mac14,9 ran macOS 26.7.1 on AC power. One warm-up and one measured launch per build completed 20 round trips and 63 verified actions apiece. The measured pair ran in reverse warm-up order. The desktop and helper exited in all four launches, all helper records were removed, and the fixture fingerprints matched. The report retains the 20 measurements within each process, including the warm-ups.

| Measured run | Build 798 | Build 799 |
| --- | ---: | ---: |
| Elapsed time for 20 round trips | 34.36 s | 33.78 s |
| Desktop CPU over the round trips | 9.94 s | 9.30 s |
| Helper CPU over the round trips | 5.18 ms | 3.78 ms |
| Desktop physical footprint, settled before → after (median) | 39.20 → 62.55 MiB | 38.59 → 62.34 MiB |
| Helper physical footprint, settled before → after (median) | 8.69 → 8.77 MiB | 8.30 → 8.31 MiB |
| Desktop CPU over the 15 s settled after navigation | 15.13 ms | 9.45 ms |
| Helper CPU over the 15 s settled after navigation | 2.14 ms | 0.88 ms |

Build 799's measured desktop footprint was 70.36 MiB at the first checkpoint and 62.45 MiB at the twentieth. From cycles 6–20, the checkpoint range was 61.84–67.59 MiB. During the 15-second settled period after the route, the desktop went from 62.42 to 62.34 MiB. It retained about 24 MiB above its initial idle footprint. Warm-ups showed the same early rise and later fluctuations. Desktop footprint did not climb steadily across these 20 cycles. Allocation ownership and behavior with a larger or repeatedly replaced set of previews remain open.

In all four launches, the settled desktop had 19 open descriptors after the route, down from 21–24 before navigation. The helper had 33, down from 38. The helper thread count remained constant within each launch. The desktop ended its settled interval within the range it used during navigation or below it. Package-idle wakeups were zero in the sampled windows. Neither process recorded disk reads or writes in any post-navigation idle sample. Active navigation reads and writes, interrupt wakeups and RSS are in the raw report.

The CPU figures cover the entire exercised workload, including Accessibility requests, and the pair is too small to estimate a build-to-build speed change. These results cover a single group with cached previews. Large libraries, cache eviction across groups and physical frame timing still require separate runs.

[Raw samples](native-duplicate-preview-resources-799.json)

## CPU attribution

A separate build 799 run sampled the desktop main thread for seven seconds at a two-millisecond sampling interval. Sampling started 4.2 seconds after launch, during the eight-cycle preview route. The measured 20-cycle runs did not use the profiler.

Of 2,887 main-thread samples, 1,850 were waiting for a Mach message in the main run loop. The call graph showed 404 samples under the Accessibility press handler, which also drove SwiftUI rendering and layout, and 380 under Accessibility attribute queries (357 batched, 23 individual). These are stack counts. The two paths show why the total CPU in the table includes both work triggered by navigation and additional test queries. The next useful comparison is input with fewer Accessibility reads while retaining destination verification, or physical input with the app in the foreground.

## Heap attribution

A separate startup heap snapshot with `MallocStackLogging=1` reported 197 allocations totaling 12,784 bytes before navigation. The two `NSXPCConnection` roots were allocated by App Intents through Link Services. The five standalone `NSArray` roots were allocated by AppKit while removing accessibility observers during SwiftUI node teardown. An earlier snapshot without stacks reported 288 allocations under three `NSXPCConnection` roots, also before any verified preview action. The instrumented launches did not yield a valid post-navigation snapshot. The heap findings therefore cover startup only. A longer foreground application run and attribution of the retained preview footprint remain open.

## Reproduce

Run on an active macOS desktop with Accessibility permission. The tool verifies the prepared packages, gives the isolated app copies unique bundle IDs, and starts fresh desktop and helper processes with warm OS caches.

```sh
rtk proxy python3 scripts/native-launch-benchmark.py dist/native/Prepared/0.8.552-798/ebb.app \
  --against dist/native/Prepared/0.8.553-799/ebb.app \
  --scenario small --runs 1 --navigation-cycles 20 \
  --navigation-route duplicates-resources --idle-seconds 15
```
