# Confirming a filtered cleanup review

Version 0.8.680 (926) pauses confirmation when a search hides every runnable action. In 925 a search for a protected original could show only **Kept**, while the footer could still move twelve other files to Trash. In 926 **Show all to continue** returns to the full plan. Clearing the search restores the normal confirmation conditions. A partial search may still confirm a review with visible actions when only additional Trash moves are hidden. The footer shows their count. Permanent deletions and tools without Undo outside the search still block confirmation.

The local action and approvals for a requesting client share this decision. The button and the handler both check the search. The acknowledgement cannot be newly checked while the search blocks confirmation.

## Mixed actions

The footer uses the existing recorded Trash inventory when available. In the mounted fixture it says that two entries already in Trash will be permanently deleted first and one will be kept. A separate line describes the newly selected file going to Trash and continuing to occupy space. Missing historical inventories keep a general explanation. The actual availability of restore remains a property of the operation receipt.

## Verification

- Two new regression tests failed against the 925 source, with six failing assertions for searches matching only a protected original or no file at all. Both cases passed on 926. The mounted tests exercise local and client approval and clearing the search.
- The 58 affected XCTest cases passed, covering review search, results, app review presentation, helper evidence and action summaries. The Go cleanup tests for Trash order, protected entries and Undo also passed.
- The packaged 926 app passed strict local signature verification. Its helper passed all seven bound-source, review and duplicate checks, including byte-for-byte preservation of the fixture files after discarding the mixed plan.
- The comparison mounts the same native sheet in both appearances, once with twelve regenerable Trash moves and one kept original, and once with mixed actions. With no additional acknowledgement required, 925 visibly offers the hidden moves and 926 disables the action. The mounted comparison makes no requests to a user service. Physical keyboard traversal and VoiceOver speech remain open.

[Compare builds 925 and 926](../../dist/native/Comparisons/925-926/review.html).
