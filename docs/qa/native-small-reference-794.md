# Find exact copies of small photos and PDFs in a chosen folder

Build **0.8.547 /793** requires a reference of at least 1 MiB for a private folder search. Build **0.8.548 /794** can use a nonempty local reference of any size in the same workflow. Choose a folder in Exact copies, then choose **Copies of a file**. A connected 794 helper explains the new scope in the native file picker.

Discovery keeps an individual record for regular files of the reference's logical size, including entries normally folded into folder totals. Unrelated small files still count toward the discovery budget. The metadata capture and content read verify the same reference stamp and parent location. The existing exact digest comparison remains the basis of a match. A small-file result still requires the private search owner and an explicit cleanup review.

The broad search and references inside an existing disk scan keep their earlier minimum. Those disk scans generally store small files in folder totals. An older helper still shows its applicable limit in the chooser.

## Verification

- Both signed helpers ran the same owned folder with a 28 KB PNG, an exact copy and a same-size edit. 793 could not produce a small-reference result. 794 returned exactly the reference and its copy. Neither broad search returned the small files. Neither search created a disk scan, and all three file fingerprints matched after both runs.
- The foreground 794 app opened the native folder and file pickers, showed the revised guidance, loaded both 96 × 96 previews and prepared a review of only the copy. The original was listed to stay. The review was discarded without approval. Both the app and its helper exited.
- The native store replay exercised a sub-MiB PNG and a sub-MiB PDF through the packaged 794 helper. Both previewed and produced the exact unapproved target, and both sets of bytes matched after discard. The existing larger-media Trash and Undo integration passed against both signed helpers.
- 48 focused XCTest cases passed. The one opt-in XCTest ran separately with the packaged helpers. All 30 Go packages and the walk, dupes, app and server race suites passed. A regression test verifies exact results, retained discovery counts, rejection of a same-size edit to the reference and rejection of an empty reference.

## Inventory cost

An Apple M2 Pro measured the same 48 KiB reference and copy among 8,000 unrelated tiny files. Both methods found the same pair. The warm benchmark ran five operations per series, with three series for each method.

| Inventory | Nodes | Allocated bytes per operation, median | Elapsed per operation, median |
| --- | ---: | ---: | ---: |
| Keep eligible size peers | 3 | 4,292,792 | 11.08 ms |
| Keep every individual file | 8,003 | 7,622,886 | 12.98 ms |

These measurements cover local discovery and content checking. They do not measure peak process memory, cold storage, real cloud providers or frame pacing. [Visual walkthrough](../../dist/native/Comparisons/793-794/small-reference.html) · [Raw benchmark](../../dist/native/Comparisons/793-794/inventory-benchmark.txt) · [Native integration result](../../dist/native/Comparisons/793-794/native-store.json)
