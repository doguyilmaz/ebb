# Return to the last Homebrew package result

In build 683, **Read again** replaced the visible completed package result with the inventory read. If the updated formula left **Updates**, finding the exact package also required changing the filter. Build 684 keeps one last reviewed package result in memory for each standard Homebrew installation. The inventory still reports its own read status. **Last result…** shows the recorded outcome, installation and time. **View package** opens the exact identity against the current installation’s inventory with the filter intact.

## Foreground replay

The native Homebrew interaction fixture stepped through setup, updating and checking the result for `aurora-tools` in `/opt/homebrew`. After verification, the workspace reported version 2.0.0, previously 1.0.0. The replay read inventory again, opened `boreal-linter` and recovered the exact `aurora-tools` result from the footer. **View package** reopened the verified 2.0.0 inspector while **Updates** remained selected. The same formula in `/usr/local` still showed 1.4.0 and had no recorded result. Returning to `/opt/homebrew` restored access to its result.

The fixture supplies package state without running Homebrew. The model tests also cover cancelled reviews, verification recovery after failed reads and a stale result action aimed at another installation. All 56 focused XCTest cases and 42 Swift Testing cases passed. The prepared app passed strict signature verification and the packaged helper passed the five bound-source smoke scenarios. The preceding build’s app executable, helper and property list retain their recorded hashes.

The full Swift package run reported 1,095 XCTest cases, including seven skipped opt-in checks, and 340 passing Swift Testing cases. There were zero failures. Each opt-in check subsequently passed with its own fixture: folder and removed-app Trash and undo, image catalog, image and PDF comparison, Quick Actions placement at the window edge, and signed arm64/universal bundle identification.

## Prepared build comparison

Three paired runs used Mac14,9 on macOS 26.7.1, one warm-up per build, fresh app and helper processes with warm OS caches, and the same owned 28-file fixture with two saved scans. Each measured process completed a foreground Storage → Browse → Storage round trip. All 12 page changes reached their intended destination. The probe verified the input and saved-scan fingerprints and the exit of each helper. Reproduce with `scripts/native-launch-benchmark.py`, the 683 and 684 bundles, and `--scenario small --runs 3 --idle-seconds 2 --navigation-cycles 1`.

| Median | 683 | 684 |
| --- | ---: | ---: |
| Window observed, ms | 441.7 | 411.5 |
| Saved workspace observed, ms (range) | 932.3 (916.4–947.2) | 945.8 (933.0–1,069.1) |
| Browse first visible change, ms | 291.2 | 292.6 |
| Storage first visible change, ms | 108.8 | 103.5 |
| Desktop idle CPU time before → after navigation, ms | 1.92 → 0.17 | 2.56 → 0.20 |
| Desktop idle RSS before → after navigation, MiB | 142.91 → 168.14 | 146.86 → 167.27 |
| Desktop idle physical footprint before → after navigation, MiB | 64.97 → 84.47 | 65.61 → 83.69 |
| Helper idle physical footprint before → after navigation, MiB | 8.17 → 8.19 | 8.00 → 8.08 |

CPU is process time over two seconds of idle sampling. Median helper CPU and the largest attributed idle reads and writes were zero in both builds. The small run shows similar navigation and post-navigation memory. The excluded 684 warm-up took 1,576.7 ms to the saved workspace, versus 1,183.7 ms for 683. First-install startup, physical frame pacing and leak attribution remain open.

## Scope

The result lasts for the app session. The focus indicator follows the native popover’s first responder. Real package operations and instrumented frame pacing remain open.
