# Compare matching Homebrew version sources

Build 705 used the app-reported version as the starting point of the row’s Homebrew update comparison. For the same app, the list showed `1.1.0 → 2.0.0`, the inspector showed the installed Homebrew package at `1.0.0`, and the review used the package version.

Build 706 compares the installed Homebrew package to the reported catalog target in the list, inspector and review. The app-reported version remains separately labelled in the inspector, full version disclosure and native row description. Missing version metadata leaves the update unavailable. A cask reporting `latest` still shows its status and installed version, with no numeric direction implied.

Two native text fields flank a reserved arrow for comparison rows. A long version can use free space from the other side. Both full values remain available in the row’s tooltip and accessibility label. Versions without a target use the full previous text width.

The mounted fixture checked painted values in the list and inspector separately at 900 pt in both appearances. That check caught truncation from the text cell’s drawing inset even with short values. The final renders show both short values in full. A 245 pt cell fixture verifies the arrow and bounds with two long version identifiers, and verifies that reused rows retire the arrow for empty or unversioned catalog targets. The 112 focused tests, strict prepared-bundle verification and six signed-helper scenarios passed. Homebrew used controlled responses for these checks.

## Startup and idle measurement

The native launch probe now samples resources without Accessibility polling. It starts sampling three seconds after the initial startup observation and checks the emitted mount timestamp to verify that the workspace had already settled for at least three seconds. The CPU and memory counters are read from the two verified process identities. The lock screen remained active, so the probe records in-process mount milestones. Visible presentation and interaction frame pacing remain open.

Three measured pairs and one warm-up per build used a generated 16,800-file saved scan and warm OS caches on Mac14,9 with macOS 26.7.1. The probe checked the generated files and saved scan fingerprint and verified helper exit for every launch.

| Median | 705 | 706 |
| --- | ---: | ---: |
| Workspace mounted, ms | 296.6 | 289.3 |
| Folder map mounted, ms | 391.7 | 390.9 |
| Desktop physical footprint at idle, MiB | 41.44 | 42.14 |
| Helper physical footprint at idle, MiB | 10.83 | 10.88 |
| Desktop peak physical footprint, MiB | 56.22 | 56.47 |

Neither process accumulated attributable CPU time or disk I/O during the two-second idle samples. This small run characterizes saved-workspace startup and idle resource use. The excluded warm-up mounted the workspace at 427.9 ms in 705 and 883.6 ms in 706. Process start to Swift entry took 34.7 and 548.0 ms respectively in those warm-ups. [Raw observations](native-idle-without-accessibility-706.json).
