# Keep exact-copy choices when repeating a search

Build **0.8.437 /683** carries the comparison, chosen keeper, skipped match and individually excluded copies across an identical exact-copy search when the new result confirms the same content hash and recorded identity for every copy. A changed match touching a prior edit stays out of review until explicitly included. The results footer names this state. A different folder, threshold or reference file starts a fresh draft. Every replacement advances the result revision and a new review still needs the current engine result.

## Baseline

In signed build 682, searched a saved scan containing two groups of three identical files. Set North `Working.bin` to Keep and unchecked North `Archive.bin` from review. North reported one proposed extra. **Search again** reverted to keeping `Archive.bin` and proposed two extras, including the previous keeper. Both groups were found again and the report supplied full hashes and file stamps.

## Verification

- The signed 683 app retained North `Working.bin` as the keeper, preserved the unchecked `Archive.bin`, and still proposed one extra after **Search again**. The compared path remained `Archive.bin`.
- Set South `Working.bin` as the keeper, then updated only that file's modification time. The new search found both exact-content matches. It excluded South and showed **1 changed match stays out of review**. **Review 1 included match** proposed only North `Original.bin`. **Stay in place** contained exactly North `Working.bin` and `Archive.bin`. Discard left the draft intact. South stayed excluded through another search and became included only after the checkbox was checked.
- 61 focused XCTest cases passed. The single opt-in case ran separately against the signed 683 helper. It repeated an independent folder search, checked the new owner and the exact retained PNG/PDF choices, then verified the scoped Trash and byte-for-byte Undo on owned copies. The first smoke attempt caught the test observer fulfilling on the previous result. The final test waits for the replacement result.
- The two foreground runs preserved all 12 source-file hashes and four saved-scan hashes. Their helpers exited and their fixture Trash directories remained empty. The prepared app passed strict deep signature verification and the three prior 682 bundle hashes matched.

The foreground replay covers repeated disk-scan searches, and the independent folder replay covers signed helper integration. Frame pacing and provider-backed files remain outside this check.
