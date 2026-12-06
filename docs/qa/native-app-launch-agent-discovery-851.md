# Apps LaunchAgent discovery cost

Build **0.8.605 / 851** keeps [850’s program-based discovery](native-app-program-reference-850.md) and avoids reopening the ancestor chain for every unrelated per-user LaunchAgent. The engine enumerates and screens small plist files through the same verified directory descriptor. It checks leaf identity, mount, local availability and read limits. Unrelated labels still participate in conflict detection. A plist that points inside the application is reopened through the full identity and content check before it can contribute removal evidence. The engine rechecks the pinned directory after enumeration and treats an unstable read as incomplete. Existing selection, approval and operation checks still apply.

## Signed helper comparison

Both packages ran on the same Apple Silicon Mac with macOS 26.7.1. Each workload contains one test app with one verified configuration and one independently labelled retained task. Alternating pairs start after one warmup per helper. The timer runs from submission of the private inspection to the ready report. Physical footprint and RSS are sampled immediately afterward. All measured runs returned both expected records with their correct scope and disposition, with every unrelated plist excluded. Neither run created a global scan or registered a service.

| Workload and metric | 850 median | 851 median |
| --- | ---: | ---: |
| 128 unrelated plists, time to report, 7 pairs | 143.18 ms | 35.29 ms |
| Helper CPU | 160.42 ms | 42.52 ms |
| Immediate physical footprint | 12.78 MiB | 10.72 MiB |
| Immediate RSS | 28.38 MiB | 27.23 MiB |
| Helper wakeups | 569 | 236 |
| No unrelated plists, time to report, 5 pairs | 13.34 ms | 14.10 ms |
| Helper CPU | 18.65 ms | 17.99 ms |

The 128-plist time ranged from 129.99 to 284.97 ms in 850 and 33.58 to 49.90 ms in 851. The small case overlapped across both builds and had a 0.76 ms higher median in 851. These warm local results measure the helper's private file check. Foreground interaction, long-session memory and real provider or service behavior need separate evidence.

## Verification

- All 30 Go test packages and the Apps, walk, app and server race suites passed. The focused Darwin test checks bounded reads, symbolic-link refusal and refusal after same-byte directory replacement.
- The 851 app and its bundled helper passed strict signature verification. The packaged installed-app fixture passed 18 checks and the absent-app fixture passed four. The fixtures verify retained data, refused changes and conflicts, and recovery of the selected configuration through Trash and Undo.
- A signed wide-workspace launch check mounted the window in both builds. The sample covers basic startup compatibility. [Raw launch report](../../dist/native/Comparisons/850-851/launch.json).

[Comparison and raw reports](../../dist/native/Comparisons/850-851/comparison.html)
