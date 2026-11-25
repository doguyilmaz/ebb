# Keep the active review detail accessible

Build **0.8.268 /514** uses one detail surface for an individual file and for the copies staying in place. It keeps the review list mounted, hides its native scroll view from accessibility, and suspends the underlying actions during detail inspection. The sheet retains its size and the review summary stays above the detail.

## Verification

- Build 513 had exposed the covered list's disabled heading and rows in per-item details. In the signed 514 app, the Batch 10 detail showed its exact location and the Back to items and Copy location controls. The covered headings, rows, acknowledgement, and confirmation were absent from the macOS accessibility tree.
- The live fixture used a 17-target review. After two accessibility scroll actions, its scrollbar value was `0.5568797399783315`. Opening the Batch 10 detail focused Back to items. Tab reached Copy location. Escape returned to Batch 10's Details button with the exact same scrollbar value. Opening and closing Copies staying in place restored the same scrollbar value and focused the keeper control.
- The confirmation was available in the list after acknowledgement and absent from the detail tree. Returning retained the checked state. Clearing it disabled confirmation again. The helper reported one unapproved review with exactly 17 Trash paths and a distinct kept path, then zero reviews and zero operations after discard. All 18 fixture files and the saved scan matched their original hashes.
- A separate mounted AppKit check exercised two hide and restore cycles using the production scroll visibility bridge. It verified the same scroll view, the same `(0, 410)` document offset, and matching native visual and accessibility visibility states.
- The full Swift run passed 929 XCTest cases with seven opt-in skips, and all 291 Swift Testing cases passed. The packaged-helper integration suite passed. Build 514 and its isolated copy passed deep signature verification and their executable payloads matched. Build 513's saved hashes also matched.

These checks establish the observed macOS accessibility tree and keyboard behavior. Spoken VoiceOver reading order and physical frame timing remain separate verification work.
