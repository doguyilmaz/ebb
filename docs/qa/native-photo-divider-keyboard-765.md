# Make the photo divider respond to its own keyboard focus

In **0.8.518 /764**, clicking the divider slider's thumb in the ordinary desktop window left the window as first responder. Right Arrow then left the reference share at 50%. A mounted control could be focused programmatically and move five percentage points, but Home and End did not reach the edges.

In **0.8.519 /765**, clicking the AppKit slider focuses it. Opening Overlay with Space from the focused toolbar button sends focus to the divider once both photos are ready. The arrow keys move the divider in five-point steps and Home and End show each photo by itself. Accessibility Increment and Decrement keep their ten-point steps. Escape from the divider closes Overlay and gives focus back to the Overlay button.

## Verification

- The mounted comparison drives real AppKit responder events and checks that the slider value and painted divider position change together at both boundaries.
- The mounted photo, PDF and layout selection passed 30 XCTest cases. The release bundle passed strict local signature verification. Its bundled helper passed the guarded preview checks for valid, changed, unowned and retired sources.
- In the packaged desktop, clicking the divider and pressing Right, Left, Home and End moved the value from 50% through 55%, 50%, 0% and 100%. Escape restored the toolbar focus and kept the same candidate. Space reopened Overlay and Right advanced to 55% with no click on the divider. The candidate location sheet showed its full path. Escape dismissed the sheet and restored divider focus with the same comparison still open.
- Both isolated launches kept the three fixture files unchanged, created no saved scan and stopped their app and helper processes. Spoken VoiceOver and a complete Tab traversal remain open.
- The full serial Swift run registered 1,193 XCTest cases with seven opt-in skips and zero failures. All 364 Swift Testing cases passed. An earlier parallel run before the keyboard handoff patch recorded three connection timeouts from `ScanCompletionEventStormTests`. That suite passed in the final serial run.

[Verification results for 764 and 765](../../dist/native/Comparisons/764-765/verification.json).
