# See which copies stay in a duplicate review

November 25, 2026. Prepared app **0.8.255 /501**.

| Before | After | Why |
| --- | --- | --- |
| Compare showed the keeper, then the final review only showed the proposed Trash targets. | The final review counts the copies that stay and opens a list with each filename and exact, copyable path. | Compare the two sets when filenames or final folder names repeat. |
| Changing a choice in Compare could make it difficult to recall the keeper of an earlier review. | The engine records the kept paths alongside the validated targets in both saved-scan and independent-folder reviews. | Reopening a review shows the choices from its preparation. |
| The first live draft displayed the Trash confirmation footer under the kept files. | The kept paths replace the table and action footer within the existing sheet. Escape restores the table and focus. | The file list and confirmation text describe the same action. |

## Verification

- In the final signed desktop build, kept Archive C’s report and Retained D’s session across two matches. The action list contained exactly three paths, including two identically named reports. The kept paths view exposed both exact paths with the Trash action and acknowledgement hidden from the UI and accessibility tree.
- The review and kept paths view measured 820 × 640 in the live captures. Escape returned focus to the kept paths button. A single-match review verified the singular label and the Back button. After saving the review and changing the session keeper in Compare, reopening showed the previously recorded keeper. Discard cleared the review and kept the current Compare choice. All five input SHA-256 values and the saved scan matched. The live sessions recorded no cleanup operations.
- Both native appearances render the button, paired exact locations and action headings within the tested bounds. A plan from an older helper decodes and uses the general review. The full native run reported 920 XCTest cases with seven opt-in skips and zero failures. All 284 Swift Testing cases passed.
- The Go tests cover the exact kept metadata on the saved-scan and independent-folder routes, duplicate proof revalidation, approval, changed files, Trash and Undo. All 30 packages in the full Go run passed, as did race checks in clean, app and server and the generated TypeScript contract check. The exact shipped helper passed the isolated integration smoke, including refusal after an edit to the retained copy and byte-for-byte Undo. The opt-in native folder test also passed with that helper and checked both recorded keeper paths, separate PNG and PDF previews, approval and Undo.
- Strict signature checks passed for the prepared app and fixture copies. Build 500’s metadata, desktop and helper hashes matched.

Measured physical frame pacing, the intermittent broad/reference first-paint defect and VoiceOver operation remain open.
