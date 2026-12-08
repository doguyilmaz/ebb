# Looking up an app’s saved preferences

Build 0.8.636 (882) groups preference files by installed bundle identifier when reading a disk scan. The earlier helper checked every preference filename again for every application. The new lookup preserves each directory's original spellings and ordering. Existing rules still decide whether an entry belongs to an app and whether it can be selected. Duplicate installations still share data and checking host-specific preferences still requires the appropriate filename and an eligible file on disk.

The saved Apps detail also handles the case where every file is kept. A running app previously offered **Quit app**, even when quitting would make no files eligible. The footer now says **This app and its files stay on your Mac**. A running app with eligible files keeps its quit action. The footer was checked in both appearances at a 610-point pane width.

## Locating the delay

On the 250-app and 10,000-preference benchmark, direct timing of the old warm inventory attributed roughly 70–71 ms to finding related files and about 1 ms to bundle ownership checks. An experimental four-worker change to ownership reads did not improve end-to-end time and was dropped. The retained change indexes the ordinary and ByHost preference directories only for multi-app inventories.

The regression test compares the narrowed candidates with exhaustive matching for every supported directory. It covers nested and short bundle identifiers, duplicate installations, case differences, similar-looking Unicode spellings, extensions and host suffixes. The normal matching and live removal checks run on every candidate. [Regression test](../../internal/apps/library_entry_test.go)

## Packaged helper comparison

The two signed helpers served the same saved tree and fixture home on an Apple M2 Pro. It contained 250 bundles, 10,002 ordinary preference files and two ByHost files. Three new helper processes per build each served one warm-up and twelve measured requests. The measurement includes the local HTTP round trip and decoding the full response. All 72 responses had the same app order, byte estimates, paths, shared-ownership flags, protection annotations and bundle permissions. The fixture bundles were owned by the current user.

| Saved Apps request | 881 | 882 |
| --- | ---: | ---: |
| Median response | 85.2 ms | 13.4 ms |
| 95th percentile | 87.2 ms | 14.9 ms |
| Helper CPU for 12 requests | 1.12 s | 0.26 s |
| Helper resident memory at the end | 28.62 MiB | 28.95 MiB |

A duplicate installation retained its shared preferences. A two-label identifier excluded a neighboring app's helper. Only the recognized host-specific file was returned. An explicit review of a preference file and a protected cache allowed the former and blocked the latter in both builds. The saved tree and scan metadata kept their original digests. [Per-request timings and process observations](../../dist/native/Comparisons/881-882/packaged.json)

The focused Swift suites passed 41 XCTest cases and six Swift Testing cases. The full Go suite passed, including the generated API contract. The app, application discovery and cleanup packages passed under the race detector. A separate signed live-inspection run passed its 18 checks, including removal and undo in an isolated home. [Packaged inspection results](../../dist/native/Comparisons/881-882/inspection.json)

## Repeated reads and allocation trace

Each helper served 120 more reads on the same fixture. After reads 20 and 120 both builds had 30 open file descriptors. Build 882's resident memory was 28.70 and 30.13 MiB at those checkpoints. Native allocation inspection reported one 32-byte allocation at both checkpoints on both builds.

In a fresh 882 process the same 32-byte XPC date object was already present before the first API request. Enabling malloc stack logging gave a 48-byte instrumented allocation at startup with the stack `runtime.osinit_hack_trampoline → xpc_date_create_from_current`. The object remained present after health and inventory reads. The installed Go runtime calls this Darwin startup workaround during OS initialization. These measurements cover the helper and its native allocations. Desktop lifetime and Go heap retention require separate measurements. [Per-process lifetime observations](../../dist/native/Comparisons/881-882/lifetime.json)
