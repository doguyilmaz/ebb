# Storage startup and scan comparison

Build **0.8.357 /603** reads **Since the previous scan** when **More about this scan** opens. The collapsed Storage workspace can finish its own reads and cache its ready state while the comparison is pending. The open section can retry a failed comparison independently. A delayed result is accepted only while its connection, scan and revision match the current request.

On the former path, even a collapsed workspace asked the helper to open the history index, decompress the applicable snapshots and calculate differences. The new regression checks zero comparison calls during the regular Storage load, one after explicitly opening the comparison and reuse after it succeeds. Event storm tests check exactly which routes the collapsed workspace uses across one or two refreshes.

## Launch measurement

Run `python3 scripts/native-launch-benchmark.py <prepared app> --against <second prepared app> --runs 7` in the logged-in macOS session with Accessibility access. The probe starts a separate app and its bundled helper on a fresh port. It uses a unique bundle identifier per prepared app and alternates which build starts first in each measurement round. Both builds open the same fixture. Saved workspaces contain two scans of an owned local APFS folder. One file grows by 12 MiB between the scans.

The monotonic process-spawn clock records the first WindowServer bounds, the helper discovery record, the appropriate workspace in Accessibility and a real branch control from the saved map. It samples the window bounds for 160 ms after the required content appears. The Accessibility probe records its own longest read. An apparent delay of tens of milliseconds can belong to observation or app work. The method measures fresh processes with warm macOS caches and leaves physical frame timing, foreground motion and build or OS cold-cache behavior open.

Seven measured pairs per fixture followed one warmup per build on an Apple Silicon Mac14,9 with macOS 26.7.1. Values are median milliseconds from spawn.

| Fixture | Window 602 → 603 | Helper record 602 → 603 | Workspace 602 → 603 | Map 602 → 603 |
| --- | ---: | ---: | ---: | ---: |
| Empty | 278 → 280 | 314 → 318 | 600 → 613 | — |
| 28 saved files | 274 → 288 | 320 → 327 | 658 → 630 | 658 → 656 |
| 16,800 saved files | 265 → 272 | 312 → 322 | 655 → 649 | 655 → 662 |

The median of the within-round workspace differences was −0.5 ms, −1.1 ms and −3.6 ms respectively. All three build ranges overlap and the longest Accessibility read was 188 ms. These samples establish a baseline. The removed comparison request is the measured reduction in startup work. Among 42 measured launches, one 603 sample changed its reported window bounds after the workspace was observed. The cause and whether any change reached a physical frame remain open. Both builds preserved every generated file and saved snapshot. Both app and helper processes exited after each run. [Raw paired samples](native-launch-603.json)

## Verification

- The full Swift suite ran 1,029 XCTest cases with seven fixture-dependent skips and zero failures. All 319 Swift Testing tests passed. The new cases cover failure and retry in a mounted disclosure and the refusal to publish a delayed comparison from a replaced scan.
- A debug app linked from the same Swift sources, with the signed 603 helper, showed the generated folder's growth after opening the disclosure with the macOS Accessibility action and scrolling the section into view. Closing hid the comparison and reopening restored the exact result. All 28 fixture files and both history snapshots, the saved metadata and the saved tree matched their SHA-256 hashes. The Argent pointer recording did not complete. The comparison appeared below the fold until scrolled in the default-size fixture.
- Build 603 passed strict deep signature verification and the bound-scan smoke with its exact helper. The 602 desktop executable, helper and Info.plist matched their earlier fingerprints.
- The focused Go history, app and server tests for history comparison and connection snapshots passed.

After the tests and app processes exited, cleanup removed 2,054,885,376 allocated bytes from the owned scratch, fixtures and captured images. Both prepared comparison apps remain available.
