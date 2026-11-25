# Find the copy that matched

Build **0.8.289 /535** carries the file path that matched a text filter into the Duplicates results. Compare shows its name and folder in the matches list. Groups uses the same name and location in its group heading. With no deliberate comparison choice, Compare opens the matching file alongside the keeper. An explicit comparison remains available, and switching matches leaves the keeper choices intact.

Enlarged Compare keeps two separate controls for stepping through matches and stepping through the extra copies of the current match. The match control follows the filtered order. The per-match review still includes all extra copies of that match.

## Verification

- A mounted regression reproduced the original behavior with three copies. Searching for `Backups/Report.bin` found the group, while the matches list said Documents and the comparison showed the Archive copy. The updated test verifies both locations, the comparison row indicator and all three copy rows. Replacing the query while showing the same group updates the result label without moving the copies viewport. The Groups heading follows the query too.
- The mounted enlarged comparison checks the position and spacing of both pagers and the review action at 760 × 454 in dark and light appearance. Selection, keeper and held-filter tests verify that pending or superseded queries carry no new review scope and that a search hit by itself makes no keeper choice.
- A local two-match dataset with an isolated helper verified the same flow from the app. Searching for `Originals` showed the matching file for each group. The enlarged pager moved forward and back. Reviewing the second match confirmed its exact Backups keeper and one Trash target under Originals. The review was discarded. Both replay runs passed all 39 executable steps without readiness warnings. All five file hashes and the scan ID matched after the last discard. The review queue and operation log were empty.
- The standard Swift run passed 1,250 tests with seven optional cases skipped. The three opt-in folder, image and PDF tests passed separately using the prepared helper. The folder test included exact-keeper review, Trash and byte-for-byte Undo in an owned fixture. Go app, server and duplicate tests passed. The new app passed strict signature verification and the previous app's executable, helper and Info.plist hashes matched.
- In the synchronous 2,000-match projection test, the three new sort medians were 24.1 ms for extra space, 36.5 ms for name and 10.6 ms for copy count. The sequential baseline measured 30.6 ms, 42.1 ms and 9.7 ms respectively. The test samples the projection used by the background worker for large results.

The mounted tests cover structure and geometry. Physical frame pacing and spoken VoiceOver navigation remain unverified.
