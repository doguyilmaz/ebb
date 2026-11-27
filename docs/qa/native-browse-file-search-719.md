# Browse keeps file search with its folder

Build **0.8.473 /719** gives each recent folder its own file search. An unvisited folder opens with all its available rows. Reopening a folder restores its query and the scroll position for that query and view. List, saved List and Large files share the query within the same folder. Contents has its own search and carries it into List when the user chooses **Search file list**.

When a different folder is still loading, the previous folder, query and table stay visible. The previous search field pauses until the destination is ready or the user chooses **Stay here**. The old AppKit editor retires on arrival. The table and its frame stay in place, and items already checked for cleanup remain checked.

## Compare 718 and 719

Open the pair from the [local comparison catalog](native-comparison-catalog.md). Use the same scan in both builds. Pick a parent with a file whose name matches `proof` and an Archive subfolder with two files that have other names. In **Browse → List**, enter `proof`. If the query hides Archive, use **Blocks** to open it and switch back to **List**.

In 718, Archive inherits `proof` and both files disappear. In 719, both appear. Search for `reference` inside Archive, go up, then reopen Archive. Check that the parent still shows `proof` and Archive restores `reference`. To check **Large files** with the same data, use files larger than 1 MiB and choose the no-age filter.

The light captures show the same mounted AppKit fixture at 1200 × 740 points. They include the arrival and the paused read. [Open the four captures](../../dist/native/Comparisons/718-719/browse.html).

## Verification

The mounted replay produced seven assertion failures on the exact 718 source. It passed on 719 with the same data, locations and actions. It verifies both queries and their visible rows, sends an action from the retired editor, and checks that the table and search field keep the same measured bounds. Separate focused tests verify saved List and Large files, filtered scroll position, recent-folder eviction and isolated chart-to-List handoffs.

The focused rerun passed 76 XCTest and 12 Swift Testing cases. Storage file-detail navigation still emits the previously recorded SwiftUI diagnostics. [Earlier Storage verification](native-storage-file-detail-680.md).

The release bundle passed strict signature verification. The two packaged helpers returned the same folder and file results from an isolated fixture. Both preserved the scan metadata, file SHA-256 values and modification times across four reads. The 719 helper passed all six selected-location, scan, replacement and duplicate checks. Foreground pointer and VoiceOver traversal, physical frame timing and desktop resource use remain open for this flow.
