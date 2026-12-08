# Saved-scan heartbeat and idle work

The previous wide launch probe recorded one 640 desktop interval with 303.10 ms CPU and 8.95 MiB of attributed reads. Four more alternating pairs of builds 639 and 640 opened the same 16,800-file APFS fixture with warm OS caches, then sampled for 20 seconds after a three-second settle. The original burst did not recur. The measured desktop CPU was 51.39–60.02 ms on 639 and 56.38–62.21 ms on 640. The desktop recorded 128 KiB of attributed writes on every measured run. Each helper exited and the saved fixture passed its fingerprint checks.

An 18-second Time Profiler trace attached to the exact 640 desktop from an isolated launch. At 8.44 seconds of trace time it captured `EbbStore.pollConnection`, application observation callbacks, and SwiftUI/AppKit layout. Separate CFNetwork samples included `CreateAndStoreCacheNode` and an `NSURLStorageURLCacheDB` write. At 13.1 seconds, 25 sampled stacks included AppKit's `writeWindowSnapshot`, including compression frames. These samples explain two classes of ordinary idle work. Attribution for the earlier 303 ms burst remains open. The File Activity recording reached its duration limit and timed out while finalizing. The incomplete 2.00 GiB trace was removed without using it as evidence.

Build 641 suppresses redundant scan notice, progress and stop-state publications during steady status polling. A heartbeat still checks the current status and disk capacity and clears real progress when the scan ends. Authenticated engine requests use an ephemeral URL session with the HTTP response cache disabled because they carry current filesystem state. [Foundation ephemeral session behavior](https://developer.apple.com/documentation/foundation/urlsessionconfiguration/ephemeral).

The footprint and disk results include macOS framework activity in the desktop process. AppKit window-state snapshot work and foreground presentation timing have their own verification scope.

## Paired release measurements

Four alternating pairs followed one warmup per build on Mac14,9 with macOS 26.7.1. The benchmark opened the 16,800-file fixture and captured a 20-second idle interval after the map was ready and a three-second settle. Values below are medians.

| Metric | Build 640 | Build 641 |
| --- | ---: | ---: |
| Desktop CPU | 70.26 ms | 55.73 ms |
| Desktop attributed disk reads | 88 KiB | 0 KiB |
| Desktop attributed writes | 128 KiB | 128 KiB |
| Desktop interrupt wakeups | 18 | 14.5 |
| Desktop physical footprint | 40.19 MiB | 40.14 MiB |
| Helper CPU | 2.21 ms | 1.36 ms |
| Helper physical footprint | 11.13 MiB | 10.86 MiB |

Paired desktop CPU changes were −2.76, +10.79, −29.59 and −22.16 ms. Desktop read counts were 96, 80, 8 and 104 KiB on 640 and 16, 0, 0 and 0 KiB on 641. The sample supports lower short-idle reads on this fixture with variable CPU results. The original 303 ms interval did not recur. Startup milestones overlapped across the two builds. [Per-run paired measurements](native-idle-heartbeat-641.json).

A second 18-second Time Profiler trace captured 60 sampled stacks on 641. Three included `pollConnection` and 25 included AppKit window-snapshot writes. The 641 capture had zero sampled `CreateAndStoreCacheNode` or `NSURLStorageURLCacheDB` stacks. The 640 capture had 71 samples, including two with cache creation and one of those with the cache database. Layout work was sampled on both builds. These are sampled stack counts, and the uninstrumented paired runs supply the resource measurements above.

## Verification

- 45 focused tests passed, including the default engine session configuration, authenticated events, replacement connection and stale heartbeat cases. The heartbeat test checks that nil progress produces no publication and that real progress clears exactly once.
- The final full Swift run passed 1,067 XCTest and 325 Swift Testing cases, with seven opt-in XCTest skips.
- Build 641 passed strict deep signature verification and all five packaged bound-scan smoke cases. The 640 desktop, helper and metadata hashes matched before and after packaging. All ten paired launches passed the fixture fingerprint and helper shutdown checks.

Cleanup removed approximately 3.53 GiB of allocated temporary trace, build and test data, including the incomplete File Activity trace. The prepared comparison bundles remain available.
