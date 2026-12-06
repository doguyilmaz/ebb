# Recover a cleanup selection after losing folder access

Build **0.8.593 / 839** places the location recovery action beside the checked items. **Check connection** verifies the saved folder when its permission or connection returns. **Rescan location** is available when the original disk reconnects with a different device assignment. **Choose location…** remains available when the original location cannot be verified. The list, filters, checked items and open inspector stay in place during the check.

| State | 837 | 839 |
| --- | --- | --- |
| Folder access denied in Clean up | Header names the issue and the footer opens the location chooser | Header explains how to restore access and the footer checks the original folder |
| Access returns while Clean up is open | The connection check lives in another workspace | The checked draft can return directly to an exact review |
| A custom rule provides no explanation | An empty Why it’s here section appears above the file | The action and recorded location lead the inspector. Explanations, impact and evidence render when present. |

## Verification

The paired local fixture scans two files with the same name in different directories. An authored rule proposes Trash for the North file only. In the signed replays, the permission failure renders with the same native outline bounds and retained selection. Builds run at 1200 × 792 in light appearance and 1380 × 900 in dark. The 839 action stays available after a denied recheck. Restoring directory access and checking again re-enables review for the same selected finding. The helper exposes just the North path in the unapproved review. Discard keeps the selection and inspector, with no operation and unchanged file identities, modification times, file hashes and saved scan files through that part of the journey.

Both 839 replays reopen the exact one-path review, verify that confirmation is disabled until acknowledgement, and move only the North file into the fixture Trash. The result opens the exact receipt in Removed files. Put back restores the original inode, bytes and modification time and returns to Clean up. The South file stays in place and unchanged. Each run records one Trash and one Undo operation for the North path only.

The mounted tests keep the outline bounds and inspector heading position across denied, checking, remounted, changed and recovered states. They verify that the recovery and selection controls fit both widths. The missing-explanation case keeps the action, impact and recorded location accessible from Overview and the available evidence in Details. The final focused run passed 59 XCTest and 79 Swift Testing cases. Both comparison bundles are locally signed. Seven packaged-helper checks passed.

This uses a real local folder permission change in separate sandboxed profiles. Real provider permissions, physical external media, spoken VoiceOver and physical display frame pacing remain separate checks. The location change was introduced while the Cleanup workspace was open before preparing the file review.

[837–839 comparison](../../dist/native/Comparisons/837-839/comparison.html) · [Replay results](../../dist/native/Comparisons/837-839/verification.json) · [Packaged-helper checks](../../dist/native/Comparisons/837-839/helper.txt)
