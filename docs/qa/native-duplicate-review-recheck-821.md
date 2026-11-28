# Repeat the same folder search after a duplicate review is refused

Build **0.8.575 /821** associates a prepared duplicate review with the folder search that provided its evidence. If the helper says the folder search expired or the reviewed files changed, the desktop retires that exact search and the refused review. A different search at the same path keeps its own evidence. The original comparison and recorded search options stay available. During this read-only state, the selection controls wait for a fresh check and the **Earlier matches** label is also exposed through Accessibility.

The review reports that no files moved and offers **Back to Duplicates**. **Search again** repeats the recorded folder and target when the controls still describe that search. **Repeat last search** remains available when the current options differ.

## Verification

The earlier native store sent a second plan request from the rejected search. The updated regressions verify that it sends neither a second plan request nor another approval for the retired review. A separate regression rejects an older plan after a new search has finished in the same folder, and the newer search stays ready. The mounted list checks at both widths and appearances keep the comparison viewport and earlier status visible.

The desktop replay uses three identical owned files named **Master.mov** in different folders. One selected file is edited after the review opens. The helper refuses that review, and every path retains its post-edit identity and bytes. In build 820 the review button is still enabled on return. Build 821 keeps the three-copy result visible and disables new review until the search is repeated. The fresh two-copy match omits the edited file. Another approved review moves exactly the selected extra to the sandbox Trash, and **Put back** restores its original inode and contents. The file edited by the fixture stays at its original path with the edit intact. The workflow runs without a saved disk scan.

Seven packaged-helper checks passed. The real helper's native store test also verifies guarded PNG/PDF previews, the chosen keeper and owned Trash/Undo. Before the final accessibility and retry changes, the full Swift run recorded 1,249 XCTest cases with eight conditional skips and zero failures, plus 376 passing Swift Testing cases. On the final source, 35 focused XCTest and 13 focused Swift Testing cases passed. The live replay exercises local folders and the Accessibility tree. Physical display timing, spoken VoiceOver and real cloud-provider locations remain separate checks.

[Signed walkthroughs](../../dist/native/Comparisons/820-821/walkthrough.json) · [Finder comparison](<../../dist/Compare Apps/05 Önce ve sonra/820-821>).
