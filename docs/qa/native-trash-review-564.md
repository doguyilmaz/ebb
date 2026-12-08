# Review the contents of Trash before emptying

Build **0.8.318 / 564** checks the existing Trash contents while preparing a review and shows the number of checked top-level items. Moving files to Trash and permanently emptying Trash are distinct outcomes in the confirmation. A mixed review handles existing contents first. The newly moved files stay in Trash and continue to use disk space.

| Before | After | User impact |
| --- | --- | --- |
| The helper checked the Trash folder, then gathered its contents at execution. | It compares names and filesystem metadata from review preparation with a descriptor-bound read before executing. | A new, replaced or edited entry requires a fresh review. |
| Emptying a folder in Trash used recursive removal. | The helper removes the checked entries individually. It reports remaining contents if a new entry keeps a folder from becoming empty. | An added descendant stays in place. |
| The saved scan assumed a successful emptying left no children. | The scan rereads the affected Trash subtree and updates its finding based on the remaining items. | Browse and Clean up reflect new moves, kept items and incomplete emptying. |

The review holds a fixed-size fingerprint. The helper checks the scanned location, unverified storage and protected items. Explicit approval is required for permanent emptying, including when a rule describes the source as regenerable. The mounted confirmation keeps the warning beside the action in both appearances.

## Verification

- The old implementation failed the new fixture for an added top-level item, an added nested item and an edited item. The new implementation refuses all three and preserves the reviewed and changed fixture files. Additional cases cover late arrivals during removal, protected branches, symlinks, unverified scanned storage, required approval, and a fresh review after refusal.
- The signed helper used an owned bound local source. It refused the stale review and kept both contents. A fresh mixed review emptied the previously checked contents before moving one selected file to Trash. Undo restored that file with the original SHA-256. The bound-source smoke test verified explicit recovery after a replacement.
- The full Swift suite passed 976 XCTest and 307 Swift Testing cases, with seven opt-in XCTest skips. The selected macOS layout tests verified both appearances and placement above the confirmation control.
- The full Go suite passed across 30 tested packages. Targeted Trash and snapshot publication tests passed under the race detector. The new package passed strict signature verification, and the previous package's desktop binary, helper and property list matched their original hashes.

## Review preparation cost

A local APFS fixture contained 10 folders, 10,000 small entries and one allocated payload. Alternating the signed helpers on the same owned source produced ten warm `POST /plans` samples per build after discarding the first sample per launch. Every review was discarded.

| Build | Median | Range |
| --- | ---: | ---: |
| 563 | 0.60 ms | 0.54–0.77 ms |
| 564 | 28.41 ms | 25.85–30.91 ms |

Build 564 reads the checked namespace and stores a digest at review time. It reuses the metadata from the open parent directory during traversal. These figures cover warm preparation on this local fixture. Large live Trash collections, physical external disks and provider transitions remain unmeasured for this flow.
