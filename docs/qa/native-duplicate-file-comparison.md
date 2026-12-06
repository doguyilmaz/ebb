# Compare file identities and keep the copies list anchored

Build **0.8.233 /479** puts the two file identities directly below the match heading. Each shows the name, location, modified date and, for the other copy, the recoverable amount. Keep and Show in Finder stay beside the file they act on. Expanding a file-only comparison exposes both paths as selectable text.

| Before | After | Effect |
| --- | --- | --- |
| File details occupied the same large surfaces as image previews | Both file identities fit in aligned, 70-point surfaces | More room for copy rows and a shorter reading path from the keeper to the other copy |
| The copies list followed the entire preview area | Its top edge follows the compact identity strip. Media uses the space below the list | Switching between a document match and an image match keeps the first row at the same vertical position |
| Expanding a file-only match enlarged its empty surfaces | Expansion shows the two exact paths | Long, similar folder names can be checked without leaving Compare |

[File baseline](images/duplicates479-file-before.png), [file comparison](images/duplicates479-file-after.png), [paired photo previews](images/duplicates479-photo-after.png).

## Verification

- The compact 1,064 × 454 mount in 478 exposed 203 points of table height and cut off the fourth row. The new layout shows four whole rows. Separate native checks verify both appearances, long and non-Latin paths, a taller media preview, PDF pagination inside the preview, unchanged viewport geometry across same-type filters and a separate restored scroll position for each match.
- The same authored dataset ran in both native windows at 1,380 × 900. The file viewport grew from approximately 193 to 352 points. The candidate file and photo viewports both started at the same normalized y-coordinate of 0.463. The expanded live photo canvas grew from 0.131 to 0.380 of the window height. These are geometry measurements.
- Two live 40-step replays passed in 12.6 seconds each. They opened both full file paths, returned with Escape, loaded two real PNGs, switched to the file match, reopened both cached previews and enlarged them inside Compare. Isolated window copies of 478 and 479 used the earlier signed helper and the same saved scan.
- A separate live decision kept Archive 04. Its review contained the other seven exact paths. The review was discarded before execution and both review lists were empty afterwards. The scan ID and all ten authored file hashes matched.
- The full Swift run reported 892 XCTest cases with seven skips and zero failures, plus 277 passing Swift Testing cases. The helper shipped in 479 passed packaged native integration and the separate Similar PDFs fixture. Strict signature checks passed for both comparison apps, with build 478's prior hashes intact.

The live measurements cover layout, the tested scroll positions and completed gestures. Foreground first-frame drawing and physical interaction timing remain open.
