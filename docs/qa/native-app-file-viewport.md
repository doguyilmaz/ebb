# Apps file review viewport

Prepared **0.8.182 /428** from `6c0bef9`.

At 610 × 540 points, build 427 gave the app file list a 221-point viewport. The fourth row in the disk-scan fixture ended at 237 points, so its location was clipped. The live inspector had the same 221 points while ready, expired and refreshing. The new assertions reproduced those bounds in light and dark.

| Before | Now | Why |
| --- | --- | --- |
| Live and disk-scan profiles repeated separate title and action layouts inside a tall fixed header. | Both use the same identity, quick actions and result-status rows. The file controls take 46 points. | The disk-scan fixture gains 35 points and shows four complete rows at the stress size. |
| Library and detail used dividers with different appearances. | The library edge and the detail’s header, filters and footer share the workspace’s one-pixel dividers. | The file list and review footer have clearer, matching boundaries. |

The live layout retains the result date, kept-file access, Check again and Stop. The previous selection remains visible and read-only during refresh and expiry. The disk-scan view still shows its source and shared-data message. Selection, reporting and approval use the existing scope and path checks.

## Validation

147 focused tests passed, with one opt-in integration test skipped. Mounted fixtures cover the 610-point stress width, the 781-point app detail at the native workspace minimum and wider windows. The disk-scan test verifies that the fourth row fits in both appearances and that the source, shared-data label and review controls still render. The live test checks identical list geometry in ready, expired and refreshing states, visible status and controls, and disabled selection for earlier results. The full workspace test checks the library and detail footer edges and the action baselines.

The full Swift suite passed 1,068 tests with seven opt-in skips. Foreground pointer, VoiceOver and animation pacing remain open. The per-file evidence content remains a separate readability follow-up.

The packaged helper passed installed and removed-app inspections in owned fixtures. The probes verified exact-scope approval, reset, Trash and byte-exact Undo, preserved shared and historical files, and refused stale metadata and reinstallation. Strict signature and version checks passed. All 770 fingerprints across 154 earlier comparison apps matched. Removing this checkpoint's test and release scratch released 1,099,603,968 allocated bytes.
