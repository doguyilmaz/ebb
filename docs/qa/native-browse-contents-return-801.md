# Keep the departing branch visible in Browse Contents

Prepared build **0.8.555 / 801**.

Returning from a descendant folder already highlighted its branch in Rings, Blocks and Columns. The Contents list restored its saved scroll position independently, so the same branch could be outside the list. This was visible in the old source with a 29-entry folder sorted by name and a long branch near the bottom.

Browse now looks up that exact branch among the destination’s visible Contents rows. It retains the stored position if the branch already fits. Otherwise it reveals the complete row above the fade and aligns the top of the list to a whole row where space permits. AppKit calculates the row’s bounds after laying out the current column width. The same table stays mounted, including behind the expanded chart.

A filter that excludes the branch is kept. A replacement scan has its own chart revision, so it cannot carry a departure hint from the former scan. The cleanup draft does not follow the revealed row.

## Verification

The baseline test reproduced the offscreen row in all six combinations of chart mode and regular or expanded navigation. The updated run passes all six, with the exact row above the bottom fade and the native table and chart frames fixed while the destination is pending. The filter, cleanup draft and replacement-scan cases also pass. The captured Blocks example uses the mounted native workspace at 1112 × 704, with a long branch title and an additional row below it.

The focused suite passed 27 XCTest and 34 Swift Testing cases. It includes Browse loading in both appearances, map hover and focus admission, List restoration and Activity receipt reveal, which share the AppKit viewport code.

The signed build completed two foreground runs. Each entered Browse, hovered a Blocks and Columns branch, opened that folder by pointer and returned by clicking Parent. All 20 verified actions retained the endpoint window bounds. The saved fixture fingerprints matched and both isolated helper processes exited. The replay verifies the observed inputs and endpoints. Continuous display pacing and physical-device input latency remain open.

Strict signature verification and seven packaged helper checks passed, covering bound folder reads, exact file details and review, byte preservation after discard, duplicate matches and recovery after folder replacement.

[Before and after](../../dist/native/Comparisons/800-801/browse-contents-return.html) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/800-801>) · [Foreground observations](../../dist/native/Comparisons/800-801/live.json)
