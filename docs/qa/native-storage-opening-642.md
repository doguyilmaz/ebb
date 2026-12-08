# Keep Storage visible during the opening handoff

During an in-flight read, a remounted Storage pane could display the first-scan welcome screen for a saved scan. Build 642 starts that pane with the saved scan and uses the dashboard's own pending states for the map, file ages and cleanup suggestions. An actual first scan keeps its welcome screen in place while results open. Its scan button shows **Finishing…** and the status reads **Preparing your results…** until the dashboard is presented.

## Held-read reproduction

The fixture starts a saved-scan read, holds its file ages and mounts Storage at 1112 × 704. The original code exposed **See where space goes** and **Start scan** while the read was held. It failed the pending-during-mount assertions when run with the new test before the production change.

With the fix, **What is taking up space**, **How old the data is** and **More about this scan** are present while the read is held. Each heading's painted region matches after release and the pane fits without an outer scroller in both states. The first-scan fixture confirms that the finishing button stays on the existing action baseline and the heading stays anchored in both appearances. The saved dashboard appears after the read states are ready.

## Window and content measurements

The live probe launches isolated copies with unique bundle identifiers, a generated Demo home and a loopback port. It compares the main window's Accessibility position and size with the WindowServer bounds. The capture is limited to the owned window and carries foreground state at both ends. [ScreenCaptureKit window filtering](https://developer.apple.com/documentation/screencapturekit/sccontentfilter).

Across eight foreground launches of isolated bundles, four each on 641 and 642, the logical frame in every successful main-window Accessibility sample was `[1030, 248, 1380, 900]`. Twelve of fifteen comparisons saw a different WindowServer frame. First compositor widths were 1352–1356 points and heights were 882–884 points around the same window center. Two observation windows ended on a 1382 × 900 compositor sample while the logical window remained 1380 × 900. The difference is consistent with the opening presentation scaling a window whose logical size is already set.

The fixture used an empty home and a saved 28-file scan for each release. The inspected 642 foreground clips show the ring artwork resolving into the first-scan welcome in the empty home and into Storage in the saved home. The saved run's map and headings stay in place as the file age rows populate. All captured launches passed the generated-fixture hash and helper shutdown checks.

The short capture and accessibility queries add observation work. This check covers the window bounds and opening content transition. Frame intervals under normal foreground input remain a separate performance check.

## Verification

- The final focused run passed 29 tests across connection startup, opening artwork, first scan, saved Storage and its layout.
- The full run passed 1,068 XCTest and 325 Swift Testing cases, with seven opt-in XCTest skips.
- The prepared 642 package passed strict deep signature verification and all five packaged bound-scan checks. The 641 desktop, helper and bundle metadata matched their recorded SHA-256 hashes.

Cleanup removed 1,638,535,168 allocated bytes of temporary builds, clips and test fixtures. The prepared comparison bundles remain available.
