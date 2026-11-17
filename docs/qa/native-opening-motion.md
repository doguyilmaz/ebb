# Branded native opening motion — build 374

November 17, 2026. Owner asks for a larger, distinctive opening experience based on ebb's liked logo, with animated rings if appropriate. This supplements the seven open workstreams.

The first implemented direction uses the original vector artwork at 192 points, instead of the previous 40-point app icon and generic spinner. The crescent stays stationary; the inner/outer segmented bands rotate in opposite directions over 16/24 seconds. A rounded ebb wordmark and short workspace-opening status share a centered composition. There is no artificial launch delay, fabricated percentage, window resize, sliding entrance or bounce.

The native implementation retains three CALayers and animates only band rotation through Core Animation. SwiftUI does not perform frame-by-frame updates. Reduce Motion and inactive scene state suppress rotation. Removal from a window, hiding and representable teardown remove animations. Original complete/menu artwork still uses the same vector geometry and palette.

Compilation and two focused native tests pass. Both light/dark 1200×740 renders have been visually inspected: the 192-point mark and readable centered text fit without scrolling. Layer tests verify two rotating bands, a stationary center, no duplicate animations on updates, disabled motion and cleanup on window detachment. The first text assertion missed a visible status in whole-window OCR; restricting recognition to the composition region resolves that diagnostic issue. The system Reduce Motion environment is read-only; inactive-scene rendering and direct motion-disable tests are verified, while actual system-toggle acceptance remains pending. Packaged live startup, motion feel and main-workspace handoff are still pending. Do not mark visual/motion acceptance complete before inspecting it. Other opening directions remain available if this approach does not meet the visual bar.


## Packaged live verification

Source `54a4771`, prepared **0.8.128 /374** passes strict deep signature verification. The isolated Apps QA received the same executable. A temporary QA-only helper wrapper delayed startup by six seconds, below the existing ten-second readiness deadline, so the opening state could be observed. The production package was never modified. Two live captures show the bands at different angles with the crescent and text fixed. The app then reaches its saved SampleDisk Storage workspace. A second launch measures both captured window images at **2760×1752 pixels**; there is no outer size change in that observation. These observations establish motion and stable captured bounds, not physical-frame pacing or an assertion that every intermediate frame is free of shifts.

The wrapper was removed and the original packaged helper restored byte-for-byte, then the QA bundle was signed and verified again. Natural launch reaches Storage without waiting for an animation cycle. All ten original fixture files are unchanged; no cleanup or service-control operation was performed. The normal installed target and earlier comparison packages remain untouched. Actual system Reduce Motion toggle, other screen scales/window sizes and instrumented frame-time acceptance remain open. The seven main workstreams continue separately.

## Preservation and cleanup

After the build/test processes completed, exact owned build/cache/render directories passed no-open-file, owner and directory identity checks and were removed: **1,375,678,464 allocated bytes /12,901 files**. All **100 prior comparison applications /500 tracked files** and **13 fixture files** retain their hashes. Prepared374 still passes strict deep signature verification. The checked light/dark renders remain in this directory. No worktrees were created.
