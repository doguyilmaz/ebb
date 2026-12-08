# First visit to Apps Updates

Native 0.8.664 (910) presents the two actions available before the first Homebrew inventory read. The primary action reads installed versions and explains that Homebrew may fetch missing package details. The second opens the existing review for refreshing Homebrew’s catalog. Browsing the page alone reads no inventory. The status area retains Stop, errors and verification feedback. Demo and disconnected sessions have distinct explanations.

The search field, scope counters and native package table appear when a successful read supplies an inventory, including a successful read with zero apps. Reading and cancelling a first read keep the starting screen in place. Refreshing an existing inventory keeps the existing list and inspector available. The footer retains its location across the first read.

## Native interaction and layout

Four XCTest cases and 34 Swift Testing cases passed in the targeted Apps and Homebrew suites. The mounted first-read fixture held the Homebrew reader pending, observed the visible reading state and verified the transition to four reported updates with one read. At 900 and 1,112 pt the two actions share a baseline in light and dark appearances. At 610 pt the actions stack and fit inside a 390 pt panel. Existing checks covered empty results, prior query and selection, cancellation, approval, failure and verification. Package operations used injected fixtures.

## Rendering cost

Both versions rendered in a native AppKit window using the same debug XCTest harness and a 900 × 704 pt workspace. Each trial opened a fresh Library pane, performed its initial layout and draw, switched to Updates, laid it out and captured its bitmap. The first trial was excluded, leaving twelve samples per version. The 909 fixture asserted one Homebrew table before the first read. The 910 fixture asserted zero.

| Median from the tab action | 909 | 910 |
| --- | ---: | ---: |
| Layout complete | 23.80 ms | 12.52 ms |
| Layout and bitmap draw complete | 32.96 ms | 18.93 ms |

These timings cover the native view hierarchy in a test process. The Mac locked before the foreground benchmark, which stopped with `displayUnavailable`. Input-to-visible-frame latency for the signed 910 package remains unmeasured. Strict signature verification passed. [Side-by-side build choices and native captures](../../dist/native/Comparisons/909-910/updates.html), [raw samples](../../dist/native/Comparisons/909-910/native-window.json) and [measurement harness](../../dist/native/Comparisons/909-910/WindowTests.swift).
