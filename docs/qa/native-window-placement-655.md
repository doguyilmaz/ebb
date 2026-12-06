# Place the first window before AppKit lays it out

Time Profiler caught build 649 changing the window frame from `WorkspaceWindowNSView.viewDidMoveToWindow()` while SwiftUI's hosting view was already laying out the same window. AppKit logged its recursive layout diagnostic. The main-thread stack contains `_NSDetectedLayoutRecursion`, `NSView.layoutSubtreeIfNeeded`, `NSWindow._setFrameCommon` and the window anchor callback. Both traces ran for three seconds against separately identified copies of the prepared apps on the same saved 16,800-file APFS fixture. The original package signatures and fixture fingerprints were checked after the runs.

Build 655 supplies the initial size at the scene level and lets SwiftUI restore a saved size. The window anchor binds the store and installs its titlebar view. The macOS 15 placement uses the selected display's visible bounds. macOS 13 and 14 use the scene's default size and center position. The macOS 12 path uses the SwiftUI window content's size proposal. Live checks ran on macOS 26.7.1. [Apple window placement and restoration](https://developer.apple.com/documentation/swiftui/customizing-window-styles-and-state-restoration-behavior-in-macos).

The follow-up trace contained 386 main-thread samples and contained no match for the diagnostic in output or sampled stacks. The 649 trace recorded one matching stack in 370 main-thread samples. This trace isolates the window-placement defect. The larger startup interval before Storage requests begin remains a separate investigation.

## First open, user resize and upgrade

The removal-only experiment, build 653, opened at 1200 × 792 points on this host and restored a resized frame. Build 654 restored the intended first-open size. Its moved command declarations stopped observing the store and left **Check for changes** disabled in a saved workspace. The final 655 build keeps the commands in the observed app root.

The final foreground smoke test opened 655 at `[1030, 248, 1380, 900]` in Accessibility coordinates. A size change produced `[1030, 248, 1260, 792]` and the next launch restored that exact frame. A separate test resized 649 and opened 655 under the same isolated bundle identifier. It restored the same reduced frame. **Check for changes** was enabled after the saved scan loaded in both final runs. The probes performed no scan or cleanup actions. The generated files and saved scans matched their fingerprints and the owned helpers exited.

## Startup observations

The launch probe alternated both builds for six measured pairs each on empty and saved workspaces. In all 24 measured launches, WindowServer's final reported frame was 1380 × 900. Both builds reported smaller dimensions early in presentation. The foreground restoration runs separately verified the logical frame.

Twelve additional saved-scan pairs ran without Accessibility or WindowServer polling. Fresh processes used warm OS caches. Differences below are 655 minus 649 within each pair.

| Milestone | Median paired difference | Range |
| --- | ---: | ---: |
| Process launch to connection start | +9.1 ms | −27.4 to +31.1 ms |
| Connection ready to overview reads starting | −3.3 ms | −9.4 to +8.6 ms |
| Process launch to folder map mounted | −2.7 ms | −55.8 to +69.8 ms |

The launch-to-map changes went in both directions. The saved-scan interval between connection readiness and the overview reads still took a median 134.0 ms in 655. This work addresses the recursive layout and initial geometry. Display presentation and frame pacing still need a compositor trace. [Raw launch observations, frame checks and sampled stack](native-window-placement-655.json).

## Verification

The full Swift suite passed 1,072 XCTest and 327 Swift Testing cases with seven optional XCTest skips. The window-size test covers a full-size display, a smaller visible area and the workspace minimum. Build 655 passed strict deep signature verification and the five packaged helper checks for scanning, rescan, identity, replacement refusal and recovery through a fresh selection. The older prepared package passed strict signature verification after comparison.
