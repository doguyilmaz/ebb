# Protected locations in Clean up

Build **0.8.274 /520** shows saved folder and sync protection in Clean up. When a finding mixes removable and kept locations, its detail shows why each known protected location stays on disk. The checked queue estimates the space still available for review. Fully protected findings remain visible in their categories and can be inspected. Saving a protection rule removes fully protected findings from the queue and keeps mixed findings checked. Clearing a rule makes the affected findings available to select again.

The saved scan still supplies the observed size. The new read projection combines that snapshot with current settings. Final review and execution use the existing live checks. Empty Trash keeps its separate per-child checks.

## Verification

- A native window opened a saved scan of three synthetic files. Two findings were checked at 13.6 MB. A separate client saved two folder rules while Clean up was open. The checked queue changed to one finding at 3.1 MB. The location list still showed both paths in the mixed finding and marked the protected path with its folder rule. Review showed one eligible Trash destination and one kept location. Discard returned to the location list. All three files kept their original bytes, the scan ID stayed the same, and the operation history was empty.
- The signed helper repeated the findings and review checks against the saved fixture. The eligible and kept paths matched the native session, and discarding the unapproved plan preserved all three files. Build 520 passed deep signature verification and the prior build's desktop executable, helper and Info.plist retained their hashes.
- The test coverage includes an escaped folder name next to a similar name, a recorded sync root and its similarly named local neighbor, a rule removed without a new scan, selection reconciliation, and protected text at narrow widths. The focused Swift run passed 88 checks. An AppKit outline fixture containing 10,000 findings mounted nine name cells.
- The full Swift rerun passed 1,233 checks with seven fixture-dependent skips. The first run skipped one of 256 candidates in the image-similarity stress test. All eight image-similarity tests passed in isolation, and the same test passed in the full rerun. The initial skip's cause remains unverified.
- The full Go suite passed on macOS, with 30 packages reporting tests. The affected packages also passed with the race detector. The web client passed type checking and all 91 tests.

## Warm findings benchmark

The Apple M2 Pro fixture used roughly one million saved tree entries, 3,000 targets in ten findings, one recorded sync root and one exact folder rule. Each row is the median of three Go benchmark runs with four logical CPUs. The measurement covers the warmed findings query and its protection projection. It excludes scan I/O, HTTP encoding and native frame timing.

| Implementation | Median time | Bytes allocated per read |
| --- | ---: | ---: |
| Build 519, fetch only | 0.0073 ms | 10,608 |
| First protection projection | 40.55 ms | 3,204,529 |
| Final protection projection | 1.56 ms | 58,818 |

The final projection indexes attached sync folders once per read. The path matcher uses the existing Unicode normalization for non-ASCII names and checks path boundaries without allocating a new prefix. Live transitions across individual cloud providers remain a separate validation pass.
