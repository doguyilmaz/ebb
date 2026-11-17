# Quick action focus and native placement

November 17, 2026. Source `359c9ed`; prepared **0.8.137 /383**. Scoped live focus and native screen-placement checks pass. All seven parent workstreams remain open.

## Change

Search uses the same quiet interaction language as the task/category rows: a filled surface, hover feedback and a one-point keyboard-focus outline. The control remains a native SwiftUI Button, accepts Tab/Space and invokes the existing dismissal-before-search path. Its geometry does not change with focus. This replaces the conspicuous default bordered-button focus ring; it does not suppress the keyboard indication.

## Evidence

**55 focused functions pass:** 39 XCTest and 16 Swift Testing functions, no skips/failures in the opt-in run. All six category/appearance renders retain a 620×476-point panel. [Light](native-quick-focus-light.png), [dark](native-quick-focus-dark.png).

The new opt-in real-AppKit test presents the actual coordinator/popover at two trailing window positions and reads the hosted content frame in screen coordinates after `didShow`. It does not substitute a mock popover or infer geometry from a capture. The visible screen is `{{0,75},{1512,873}}`; the content frame is `{{879,381},{620,476}}` in both cases. At zero trailing inset it is inside the owner; at 180-point inset it extends beyond the owner but stays completely inside the visible screen. This distinguishes native popover placement from parent-window capture clipping. No custom positioning workaround was added. [Exact measurements](native-quick-focus-placement.json).

The test requires `EBB_TEST_VISIBLE_POPOVERS=1` because it temporarily presents its own test windows, which it tears down. Ordinary headless runs skip this one test explicitly. Two positions on the current display do not prove all display arrangements, window movement while open or physical frame pacing.

## Live acceptance

The isolated signed QA copy was activated before opening Quick actions. The new thin focus outline and filled Search surface were visible; the previous thick outer system ring was absent. Tab moved focus to Make room and removed Search highlighting without moving its bounds. Shift-Tab returned to Search; Space dismissed the popover and opened the command panel with the search field focused. Escape returned to the unchanged Storage workspace, still Ready to scan. No scan, maintenance or removal ran. The QA app was closed and its absence confirmed.

Pointer targeting remains a separate gate because CUA currently exposes the parent-window tree for this popover. The current-display placement test is accepted; multi-display positioning, movement while open and physical frame pacing remain unverified. The macOS 12/13 fallback still retains the platform focus effect because `focusEffectDisabled` is available from macOS 14; current live acceptance is on the installed newer system.

## Preservation and cleanup

The exact prepared bundle passes strict/deep signature verification. All **109 prior comparison apps /545 hashes** and the owned fixture file remain unchanged; both prepared and isolated QA bundles are preserved. After terminal sessions, process/open-file and directory-identity checks, the finished Go cache and redundant render scratch were removed: **1,795 files /165,572,608 allocated bytes**. One active native scratch at `/private/tmp/ebb-quick-focus-383-build` is retained for the immediately following Maintenance layout iteration, avoiding another full native-package rebuild; remove it once that follow-up finishes. [Verification record](native-quick-focus.json).
