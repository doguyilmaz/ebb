# Move between copies in Compare

Build **0.8.276 /522** adds previous and next controls for matches containing at least three copies. The count describes the extra copy currently beside the keeper. The controls stay available in the enlarged comparison. Boundaries disable the corresponding action. The two-copy layout has a single possible pair and leaves out the controls.

Stepping changes the compared file. The keeper, review scope, and compact list's reading position stay in place. The explicit Keep action still exchanges the two roles. Review continues to include the other copies in the match, including files outside the visible pair.

## Verification

- The first live pass exposed a stale **Compared** marker in the native outline after the right-hand preview moved to another file. The outline now consumes the same comparison change as the preview. Test coverage verifies that a mounted row updates before another layout pass.
- All 32 focused Swift tests passed. They cover stepping across a keeper in the middle of the result, the first and last positions, a superseded result, the unchanged exact review paths, row-marker synchronization, and the same measured list geometry and scroll offset after stepping. The 1,064 × 454-point mounts passed in light and dark with the control visible in compact and enlarged layouts. Existing paired preview and list lifetime checks passed.
- The full Swift suite passed 1,236 tests with seven fixture-dependent skips.
- The signed helper found four exact PNG copies and a separate two-copy file match in the isolated live fixture. Moving from the first to the second extra copy placed the outline marker on the same path as the preview and preserved the scroll value. In the enlarged layout, the last position disabled Next. Two 1,280 × 800 images loaded and remained mounted when Keep switched the roles. Review contained exactly the other three PNG paths, with the keeper recorded separately. Discard restored the enlarged comparison. Returning to the compact layout restored the same scroll value. The two-copy match showed its single pair and no pager. All seven test files and the scan ID remained unchanged, and the review list and operation history were empty.
- The packaged helper passed the native folder-store probe for guarded PNG/PDF previews, exact-keeper review, Trash and byte-for-byte Undo against owned files. Strict deep signatures passed. The previous bundle's executable, helper and Info.plist matched their recorded hashes.

The live fixture also showed a truncated **Search with options** label when the current minimum differed from the recorded result. Physical frame pacing remains open. [Build 523 fixes the label and verifies both search scopes.](native-duplicate-search-controls-523.md)
