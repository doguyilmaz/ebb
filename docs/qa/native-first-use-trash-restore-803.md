# First scan through Trash and Put back

Signed build **0.8.557 / 803** completes the first-use cleanup in four fresh isolated profiles on the same 192 MiB APFS image. The volume had 7.6% free before the runs. Storage identified **Project Archive** as its largest folder. The review selected one long-named movie in that folder. A second file with the same name lived in **Media Library**.

| Appearance | Window | Browse |
| --- | --- | --- |
| Light | 1380 × 900 | List |
| Light | 1200 × 792 | Rings |
| Dark | 1380 × 900 | Rings |
| Dark | 1200 × 792 | List |

Each run opened the location chooser and native folder panel, scanned the fixture, opened the largest folder, inspected the file, and prepared its exact **Move to Trash** action. The helper reported one unapproved item for that path and 51,380,224 bytes. The action stayed unavailable until the acknowledgement was checked. The scan counted five files, four after the move and five after **Put back**. It returned to the original scanned byte total. All five original paths, inodes and content digests matched at the end of each run. The dark minimum run also confirmed that an occupied destination kept its inode and bytes, while the original remained in the owned Trash until the collision was cleared.

## Removed files

In build 802, the same cleanup showed the original Trash receipt and the Put back receipt as two rows for the same file, both titled **Restored**. Build 803 shows a single row in **This cleanup** when the completed records match by original operation ID, plan, path and size and neither needs attention. The inspector shows the time of each operation and the original location. The full history retains distinct Trash and Put back rows, and the helper still records both events. The scoped row remains discoverable by searching for Put back. If the original arrives on an older page, selection follows it. Unmatched or warning records keep their own row.

**Back to Browse** returned to Project Archive in the same map or list mode with the restored file visible. All recorded window bounds matched within each run, and the first pane had no outer scroll area. The four candidate runs produced 41 verified captures. The dark minimum 802 comparison adds 11 captures. All five app-owned helpers shut down.

Strict local signature verification, 13 XCTest cases, 22 Swift Testing cases and seven packaged-helper checks passed. Checks include paged selection, unmatched and warning receipt visibility, exact review and discard, and rejection after a selected folder is replaced. The path and digest checks apply to the owned disk image. The fixture finished scanning between accessibility observations. Continuous display pacing, actual Finder navigation, spoken VoiceOver and the public product screenshots remain separate checks.

[Live walkthroughs and comparison](../../dist/native/Comparisons/802-803/index.html) · [Run evidence](../../dist/native/Comparisons/802-803/journeys.json)
