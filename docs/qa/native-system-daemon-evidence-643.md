# Kept system service configurations

The selected-app check reads the standard third-party macOS LaunchDaemon folder and records a plist when its configured program points inside the selected app or inside that app's earlier bundle path. The filename and label alone do not match an app. Apps and Left behind show the exact plist, service label and configured program in Background helpers. Kept and the live removal review carry the reason the plist is outside the selected actions.

The source is chosen by the engine. Demo and overridden homes omit the host directory. The reader uses the existing bounded, no-follow plist reader, reports a partial result if the source cannot be fully read, and retains only configuration evidence. These rows are shared and uncertain, carry no measured scope or private removal proof, and have no service-control actions in the app inspector. The system service label belongs to a separate domain from a per-user LaunchAgent label. [Apple launchd directory and domain guidance](https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingLaunchdJobs.html).

Pearcleaner's source inventory includes the system LaunchDaemon location. Mole's current batch workflow lists system-level references in its review and keeps their execution list empty. This delivery covers exact bundle-path evidence within ebb's Apps workflow. [Pearcleaner location list](https://github.com/alienator88/Pearcleaner/blob/7724df7111bff82ae243301cf701992ef05ecf19/Pearcleaner/Logic/Locations.swift#L102) · [Mole review handling](https://github.com/tw93/Mole/blob/main/lib/uninstall/batch.sh#L2193).

## Verification

- The installed-app engine fixture reads a differently named system plist and ignores a configuration that names a near-match bundle outside the selected path. The fixture tries an explicit plist selection through plan preparation, which refuses it. The app-only draft lists the exact plist and protection reason outside review.
- The absent-app fixture reads a binary plist using its configured executable argument. It exposes the earlier bundle path as a historical reference and refuses that file as a removal selection.
- Environment checks cover the default directory and isolated homes. The native evidence fixture opens the retained file at a narrow pane size and checks its visible service label, program, path and historical context.
- The three focused Go regressions pass with the race detector, and the complete Go suite passes. All 26 focused Swift tests pass. The full native suite records zero failures across 1,076 XCTest cases including seven optional skips, and 325 Swift Testing cases. The 414-point mounted inspector shows the full fixture plist and program paths, and the earlier-location explanation fits within the pane.
- Strict code-signature validation passes for the prepared 0.8.397 build 643. The installed-app, absent-app and opt-in native Left behind store probes pass on its signed helper. These probes use isolated homes and exercise review, owned Trash and byte-exact restore. Build 642's app executable, helper and bundle metadata still match their pre-build SHA-256 hashes.

The source check does not establish registration, exclusive ownership of a program or that a daemon is orphaned. Broader evidence for programs outside the app, declared associations in system registrations and direct native field testing on real installed daemons remain open.

## Packaged helper workload

Five alternating pairs after one warmup per build used the same generated 55,032-file, 279-directory fixture on local APFS. The Apple Silicon Mac14,9 host had 32 GiB of RAM and macOS 26.7.1. Each full scan started a fresh process with warm filesystem caches. All pairs enumerated the expected counts and bytes, used incremental refresh, found the same 16 exact duplicate groups, preserved every keeper and restored all fixture copies byte-for-byte.

| Metric | 642 median (range) | 643 median (range) |
| --- | ---: | ---: |
| Full scan | 83.3 ms (78.5–86.2) | 80.5 ms (77.3–83.0) |
| Full-scan CPU | 0.15 s (0.14–0.16) | 0.14 s (0.14–0.16) |
| Full-scan peak RSS | 26.97 MiB (26.28–27.44) | 27.16 MiB (26.20–27.98) |
| Unchanged refresh | 186.4 ms (178.3–336.7) | 195.9 ms (186.4–271.3) |
| Exact duplicate search | 21.6 ms (15.8–25.8) | 20.9 ms (18.8–22.0) |
| Prepare review | 2.8 ms (2.5–5.0) | 2.9 ms (2.3–3.1) |
| Trash 16 reviewed copies | 19.2 ms (16.0–26.9) | 18.6 ms (17.6–22.6) |
| Restore one copy | 8.6 ms (7.0–8.8) | 8.5 ms (7.7–8.6) |

Every measured range overlaps its counterpart. These samples provide a helper baseline for this fixture. They omit host daemon discovery, desktop CPU and memory, frame timing, sustained use and leak attribution. [Raw observations](native-workload-643.json) · [Release performance checks](../NATIVE-REMAINING.md#3-measured-performance-and-resources--open).

After the last probe, the owned build and QA scratch was verified unused and removed. It accounted for 1.504 GiB of allocated blocks. Both prepared comparison apps are retained.
