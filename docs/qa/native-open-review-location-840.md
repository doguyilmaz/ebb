# Recover access while a file review is open

Build **0.8.594 / 840** keeps a bound file review open when the service is denied access to its saved location. The operation buttons pause and the acknowledgement is cleared. **Check connection** is available for the original folder. It requires the matching folder identity and an affirmative readability check. After access returns, the same review and file list remain available. Any subsequent operation requires a new acknowledgement and the service’s existing approval and execution checks.

| State | 839 | 840 |
| --- | --- | --- |
| Confirmation encounters a folder permission error | Review pauses with a generic changed-location message | Review identifies the access problem and clears the acknowledgement |
| Access returns to the original folder | Recovery is outside the review | Check connection is in the review footer |
| Location or identity changed | The old review is paused | The old review is paused and recovery for the original folder is unavailable |

The server preserves the existing conflict boundary. Its response distinguishes a directory permission error from a moved folder or a different directory at the same path. The independent-folder Duplicates return action remains available for its separate search scope.

## Verification

Both signed builds ran at 1200 × 792 in light and 1380 × 900 in dark. Each opened and acknowledged one exact Trash target, then attempted to confirm after directory read permission was removed. Build 839 kept the acknowledged state visible alongside its general location error. Build 840 cleared it and held the same sheet open. Checking while access was still denied left the plan unapproved. With permission restored, the original review ID and target were available, but the action stayed disabled until acknowledgement. The test discarded the review. The target, its same-name neighbor, and the saved snapshot files retained their inodes, SHA-256 hashes and modification times. No file operations or new scans were recorded.

A fifth signed replay put a different local directory at the exact original path before rechecking. The review reported **Scan location changed**, removed **Check connection**, and kept acknowledgement and confirmation unavailable. The original and replacement fixtures were preserved, and no file operation was recorded. [Replacement replay](../../dist/native/Comparisons/839-840/replacement.json).

The server regression also covers denial before execution of an already approved plan. The Swift transport fixture exercises typed refusals during either approval or execution and rejects a metadata-only recovery response. The native layout test checks the selected row and confirmation baseline across denied, checking and replaced-location states. The focused run passed 20 XCTest and 38 Swift Testing cases. The full Go suite, server race suite and seven packaged-helper checks passed. These runs use controlled local permission changes. They leave provider-specific behavior and physical media testing open.

[839–840 comparison](../../dist/native/Comparisons/839-840/comparison.html) · [Replay results](../../dist/native/Comparisons/839-840/verification.json) · [Packaged-helper checks](../../dist/native/Comparisons/839-840/helper.txt)
