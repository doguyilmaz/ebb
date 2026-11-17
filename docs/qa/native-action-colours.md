# Native action colour consistency — builds 377–378

November 17, 2026. Source `765b22b`. Primary actions previously inherited macOS blue while Scan and some individually tinted actions used ebb's teal. The shared primitive button style now supplies the same brand tint, retaining the native prominent button implementation. Destructive primary actions use a separate red. Scan/Stop label ink adapts to appearance; the dark Stop label no longer uses white over the light orange fill. Actions, dimensions, cancellation and command state are unchanged.

## Verification

- Existing focused tests pass: 25 XCTest functions and 12 Swift Testing functions, zero failures or skips. Coverage includes scan feedback and bound commands, duplicate comparison, cleanup decision, Homebrew progress/management, background control and service review layouts. This is scoped regression evidence, not whole-app acceptance.
- Temporary native SwiftUI component renders cover light/dark appearance, enabled and disabled actions, secondary/quiet buttons and a destructive primary button. Both appearances were visually inspected. The fixture uses the actual shared style/theme, with representative Scan/Stop native buttons; it is not a complete ScanControl live-state test.
- The coloured fill bounds of five enabled controls are identical before/after in both appearances (10 comparisons at 2× scale). The colour mask cannot measure the low-saturation disabled light button, so it supplies no geometry conclusion for that control. Actual window/frame pacing and all intermediate states require separate checks.

## Unresolved duplicate painting and live capture

This change does not resolve the earlier broad/reference duplicate presentation defect. A follow-up capture attempt on the existing isolated 376 QA app failed with `cgWindowNotFound`; selecting macOS Preview also timed out. A three-second sample of the owned QA process found 1,037 of 1,072 main-thread samples in the normal AppKit event wait. That does not establish the cause of missing paint, guarantee responsiveness or prove a capture-only defect. No speculative production redraw, layer or timer workaround was added.

After native Quit failed through the same capture error, only the verified disposable QA app/helper processes were terminated. The user’s other applications and all fixture files were left intact.

## Packaged live follow-up

A fresh isolated 377 bundle restored native capture. Active Duplicates primary actions use the intended teal, but the inactive window exposed a real regression: Scan's explicit dark label was too dark over the system's inactive grey fill. Source `fc0d9e2`, prepared **0.8.132 /378**, uses the native primary label outside the key-window state. Live378 verifies readable inactive Scan and the intended active Scan/Search again/Review extra copies appearance. The settled Duplicates pane is populated; broad/reference transition painting is still not resolved. Neither a full running Stop interaction nor all appearances/accessibility settings were accepted live in this pass. The component renders cover the Stop colour adjustment.

Both fresh test applications quit normally. The normal installed application remains unchanged. 377 is retained as a comparison checkpoint with the known inactive-label defect; 378 supersedes it.

## Open scope

The seven parent workstreams remain open. Segmented controls and selection styling, whole-screen design, duplicate first-frame painting, physical interaction and measured frame pacing still require work. The existing branded opening animation remains included; system Reduce Motion and instrumented motion acceptance remain open separately.

## Preservation and cleanup

Across the two scoped selections, 37 unique XCTest functions and 12 Swift Testing functions pass (49 unique functions; reruns are not counted again). After build/test/render processes completed, four exact owned build/cache/render directories passed owner, directory identity and no-open-file checks and were removed: **13,092 files /1,453,809,664 allocated bytes**. This is removed allocation, not a net APFS free-space claim. All **103 previous comparison apps /515 file hashes** and **six original fixture files** remain unchanged. Prepared378 still passes strict deep signature verification. The temporary discovery shortcut was removed by exact inode/target match; its target directory remains intact. Both newly prepared comparison apps and the small rendered evidence are preserved. No worktrees were created.
