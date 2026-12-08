# Keep cleanup review tied to its scan

Prepared app **0.8.282 /528** carries the scan ID from the displayed findings into review preparation. Cleanup finding IDs identify rules and can repeat across scans while their targets change. The helper now rejects a request when the supplied scan ID differs from the snapshot used to prepare that review. The native app refreshes and asks for a new selection. The field is optional for older clients and helper responses.

The selection footer flags permanent deletion among checked findings, including checked items outside the current filter. Its review button captures the same checked set displayed in the footer. Individual and category reviews retain their independent scopes.

## Verification

- Build 527 reproduced the issue using one owned rule and two scans. The rule ID remained the same when a second file appeared. A request from the first scan produced a review containing both paths. Build 528 returned HTTP 409 and registered no review for the same stale request. A request carrying the current scan ID and a legacy request both returned the exact two current paths. The fixtures retained their original hashes and the operation history stayed empty.
- The native transport test starts with a checked item from the previous scan. It checks that the posted request contains that scan ID and that the refusal fetches new status and findings, clears the old checks and leaves the review sheet closed.
- The live native fixture checked one Trash finding and one permanent deletion. Filtering the permanent item out retained both checks, showed **1 outside filter** and kept the permanent deletion message visible. The signed packaged helper's pending review contained the two exact fixture paths and the distinct actions. The user could discard, inspect both checks, restore the filter and clear selection. Both file hashes and the scan ID matched. No operations or pending reviews remained.
- The 35-step macOS playback passed twice. The readiness probe at the review sheet reported small pixel changes during both runs. The exact filenames and distinct Trash and permanent-deletion labels were checked after that wait. Physical frame timing and VoiceOver speech remain unverified.
- The focused Swift run passed 64 tests, including the selection-footer layout in both appearances. The full Go run passed across 30 tested packages. The new route regression passed under the race detector. The generated web types passed type checking and all 91 web tests. The packaged helper passed bound-scan identity, replacement refusal and recovery checks. Build 528 passed strict signature verification and build 527's recorded app and helper hashes matched.
- The full Swift suite passed 1,241 tests with seven fixture-dependent skips.
