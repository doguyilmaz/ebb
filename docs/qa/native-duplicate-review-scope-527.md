# Carry the keeper into duplicate review

Prepared app **0.8.281 /527** names the scope of the bulk action in Exact Copies. The footer shows the number of matches it will review. A filtered view says the count is visible matches and explains that review includes every extra copy in those matches. The comparison's individual-match action keeps its separate copy count.

The review immediately shows where a single keeper stays. It derives the short location from the verified paths in that plan. A live run of the first draft showed that normal middle truncation could obscure the distinguishing folder within a long absolute path. The final rendering leads with that folder and retains the exact path in accessibility, the tooltip and **Full path**. Reviews with several keepers show the count and open **Kept locations**.

The kept-locations inspector uses the existing sheet space. The proposed-action list, acknowledgement and Trash confirmation are hidden while it is open. Escape or Back returns to the existing list. The prepared plan still supplies all kept and proposed paths.

## Verification

- An isolated macOS fixture contains two verified matches and five authored files. The document match contains three files with identical names and repeated trailing folders. Filtering to the document match, then choosing the Archive library copy, prepared a review with that exact keeper and the other two exact document paths. Clearing the filter prepared a second review with two exact keepers and three exact targets. Inspecting the kept locations hid the Trash confirmation. Escape returned focus to **Full path** in the single-match review. Both reviews were discarded and all five input hashes matched. The scan ID stayed the same and no cleanup operation was recorded in this UI fixture.
- The 47-step macOS playback passed twice consecutively against the final sources and the byte-identical bundled helper. Both runs reported small pixel changes during three readiness waits around the multi-match sheet. All destination, path and hidden-action checks passed. A separate final-source check confirmed the review sheet frame stayed identical when opening the kept path. Return while inspecting that path did not execute the acknowledged review. The backend still showed the exact pending review, zero operations and five unchanged files.
- Forty-five focused native tests passed. Rendered checks cover both appearances, the short location at 820 × 450, the multi-keeper control and the exact location list. The underlying comparison tests cover 1,112 × 704 and 1,292 × 864, including stable table geometry and visible review controls.
- The full Swift suite passed 1,239 tests with seven fixture-dependent skips.
- The isolated real-helper integration passed with the exact packaged helper. It checks folder search, guarded PNG and PDF previews, explicit keepers, Trash of owned test copies and byte-for-byte Undo. Strict package signature verification passed and build 525's saved hashes matched.

Host-level VoiceOver and physical frame pacing remain open.
