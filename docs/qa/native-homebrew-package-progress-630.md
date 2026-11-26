# Homebrew package progress, build 630

The operation strip gives the current action its own label. Long package names shorten within the remaining space, with the full progress message available on hover and to accessibility clients during execution. The strip keeps the previous-inventory message visible while Homebrew checks the installed result.

**View package** opens the operation’s package inspector. When the current results contain that package, the native table brings its row into view once. A package outside the current results opens in the inspector with the existing **Show in list** action for expanding the results.

## Verification

- Mounted Homebrew in light and dark at 900 and 1112 points. The 900-point cases include a package name longer than 100 characters in both appearances. Held validation, execution and inventory verification each expose the current action and a readable part of the package name. The list frame stays identical and the step track and Stop button retain their pixels when **View package** appears. A failed follow-up leaves the prior list visible and directs the user to read inventory again.
- The AppKit list check selects an offscreen row and verifies that selection alone preserves the viewport. An explicit reveal moves to that row, and reprocessing the same request after manually scrolling leaves the viewport in place.
- The focused run passed 55 XCTest and 39 Swift Testing cases. Homebrew execution used injected inventory and controlled fixture processes. Live installed-package updates, foreground VoiceOver and physical frame pacing remain open.
- Build 630 passed strict deep signature verification and all five packaged bound-scan smoke checks. Build 629 passed signature verification and its recorded executable and metadata hashes matched.

## Full-suite baseline comparison

The full run executed 1,063 XCTest cases, including seven opt-in skips. Five cases failed, and all 325 Swift Testing cases passed. The same five cases failed on an isolated rerun. A fresh build from the previous checkpoint (`2e6394a`) reproduced all six failed assertions with identical values on this Mac.

| Screen | Open verification |
| --- | --- |
| Mixed cleanup review | The two column origins measured 2.5 points apart from their expected alignment. |
| Browse file detail | The painted Back label center differed by 3.75 points between loading and loaded. |
| Duplicate review | The recorded keeper path’s measured vertical bounds overlapped the preceding label by 0.37 points. |
| PDF comparison | The painted page readout center differed by 14.38 points after changing candidates. |
| Workspace navigation | The new sidebar label was absent from the text recognition result during the field editor test. |

These are reproducible test failures on this Mac. Direct geometry and interaction checks remain open to establish which measurements correspond to visible behavior.
