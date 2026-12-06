# Native preview reads during folder activity

Build **0.8.292 /538** uses the same directory identity check during open and after read. An unrelated addition or removal in an ancestor can change that directory’s timestamps and size while the selected file stays intact. Preview reads and app executable inspection now accept that activity when the directory’s device, inode, mode, owner and flags still match. Files retain exact metadata checks. Replaced directories and changed permissions still invalidate the read.

## Before and after

The probe compiled the production `DuplicatePreviewReader` and its dependencies twice. Only `ArchitecturePath` differed between builds. Each invocation read the same owned 256-byte file 2,400 times with an idle ancestor and another 2,400 times while a writer created and removed one unrelated entry in the ancestor. It compared every accepted read with the original bytes and checked the target stamp afterward. All fixtures were on local APFS.

| Reader | Quiet refusals | Refusals during writes |
| --- | ---: | ---: |
| 537, run 1 | 0 / 2,400 | 939 / 2,400 |
| 537, run 2 | 0 / 2,400 | 1,111 / 2,400 |
| 537, run 3 | 0 / 2,400 | 1,001 / 2,400 |
| 538, run 1 | 0 / 2,400 | 0 / 2,400 |
| 538, run 2 | 0 / 2,400 | 0 / 2,400 |
| 538, run 3 | 0 / 2,400 | 0 / 2,400 |

Every case also replaced the test file with different bytes at the same length and the same modification second. The old request was refused. A newly observed request returned the replacement bytes. The repository regressions cover the actual preview reader during ancestor writes and the descriptor chain after changing a directory’s permissions. Existing cases exercise renamed parents, modified leaves, symlinks, cancellation and descriptor release.

The probe measures read reliability under one workload. Cloud placeholders, removable-volume disconnects and visible frame pacing have separate verification requirements.

## Package verification

The full Swift run passed 953 XCTest cases and 301 Swift Testing cases. Seven opt-in XCTest cases were skipped in the default run. The prepared app and its helper passed strict recursive signature validation. The build 537 app executable, helper and metadata matched their pre-test hashes.

Six of the opt-in cases passed in separate runs. Four ad-hoc signed app bundles exercised single and universal architectures. The 538 helper exercised photo and ordered PDF previews, a 600-image catalogue, selected-folder review and Trash/Undo, and review and Trash/Undo for an earlier app. All file operations used owned fixtures. The visible popover test remained skipped and the prepared app was not launched for a foreground check.
