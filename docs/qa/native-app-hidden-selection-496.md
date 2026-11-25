# Inspect an app removal selection across filters

November 25, 2026. Prepared app **0.8.250 /496**.

| Before | After | Why |
| --- | --- | --- |
| The review footer counted selected files outside the active filter. Reaching them required changing the scope and separately clearing the search. | The hidden count is a button that opens Selected with the complete eligible draft in view. | The same row explains the difference between the visible list and what the review will include. |
| Changing the file filter to inspect a draft lost the earlier search. | Back to filter restores the exact text and scope. Manual filter edits take precedence. | The user can check a draft and resume their file search in the same pane. |

Both live and disk-scan app details use the same navigation and footer. The checked paths, selected bytes and app-versus-data scope still come from the original inventory and draft. The navigation can be used when the earlier draft is read-only. The review continues to check inspection freshness and ownership.

At 610 points, the count and size share a row with the link. The earlier-draft label shares a separate row with kept-file evidence. The decision bar stays at 88 points with the quit and review actions in place in both appearances.

## Verification

- The focused run passed 34 XCTest cases and one Swift Testing case. The outline test checks the file paths and draft through both filter changes. The rendered footer test checks both links, the count, the earlier-draft label, kept evidence and both action labels in light and dark.
- The complete Swift package run finished with zero failures. XCTest ran 913 cases, with seven opt-in skips. Swift Testing passed 283 cases.
- An isolated copy of the signed release app used the same desktop executable payload and an identical packaged helper. In its live Apps library, Caches hid one of two selected locations. Show 1 hidden showed the cache and preference file with both still selected. Back to filter restored Caches and the All scope. The review from that view listed exactly the cache and preference locations, stated that Sketchpad stays installed and required approval before moving files to Trash. Discard returned to the same filter and selection.
- The packaged helper integration passed. Its helper hash matches the final 496 bundle. The demo helper stopped on quit, no pending review or operation records remained, and the four fixture files matched their original hashes. The prepared 495 bundle's executable, helper and Info.plist matched their recorded hashes.

This run measures the footer layout and checks the review through discard. VoiceOver speech, foreground frame timing and actual Trash execution remain outside this checkpoint's live check.
