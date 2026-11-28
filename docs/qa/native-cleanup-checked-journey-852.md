# Clean up from checked items to results

Build **0.8.606 / 852** shows how much of the checked selection belongs to each proposed action. The total and the estimates by action use the recorded review size, which excludes protected locations. The selection count is for the whole draft even while its list is filtered. Review preparation takes the existing status space in the header and keeps Cancel available there.

The review names the size going to Trash when all runnable items are Trash actions. On a mixed result, the sheet opens on **Needs attention** if there are both attention rows and regular results. The total outcome counts remain in view. Turning off the filter shows every result, and the action to open **Removed files** remains available. When all completed items went to Trash, the report labels their size accordingly. Moving a file to Trash still uses disk space.

## Verification

- 63 XCTest and 63 Swift Testing cases passed. Mounted light and dark checks cover three proposed action types, an excluded location, a long review preparation name, the fixed native list and footer, and search and filter toggles on a mixed result. The partial-result fixture includes twelve successful Trash actions, one refusal and one unprocessed item.
- The locally signed 851 and 852 apps replayed the same two-file review in isolated homes. 852 ran in both appearances at the minimum and preferred content sizes. The review contained exactly the two `Review Copy.mov` paths and required acknowledgement. The test replaced the North copy after the review arrived. The helper refused North and moved South to the fixture Trash. In 852 the first result displayed the North refusal and retained the South success count. The full results exposed the South Trash action again. **Open Removed files** and **Put back** restored South’s exact inode, modification time and bytes. North’s old file, replacement and unrelated neighboring original were unchanged.
- The candidate passed strict bundle signature verification. The packaged helper passed all 18 executed integration checks, including mixed-review discard, partial execution and exact-byte Undo. The foreground replays used synthesized Accessibility actions on a Mac with local APFS fixtures. Spoken VoiceOver and physical input pacing remain outside this verification.

[851–852 screenshots and reports](../../dist/native/Comparisons/851-852/comparison.html)
