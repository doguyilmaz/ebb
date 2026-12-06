# Search completed cleanup results

Build **0.8.453 /699** keeps search available in long cleanup results. The result opens with the full set of rows. Search matches a recorded file name, original path or recorded remainder path. The search status reports the visible and total result counts while the summary keeps the totals for the full execution.

The rows come from actual operation receipts, manual entries without a receipt and the unprocessed tail of the original plan. Search preserves the exact path and each row’s recorded outcome. It can reach a file that stayed in place when cleanup stopped, even if other folders contain files with the same name.

## Compare 698 and 699

Use a disposable review fixture with at least 13 targets. Include same-named files in two folders and stop with one of the two still unprocessed. On completion, look for the search field above **Outcome**. Search for the containing folder of the remaining file. The result should show that path and **Not processed** while retaining the complete outcome counts. Clear the search to see all receipts again.

For large results, the existing cancellable search worker handles matching. The visible rows stay in place during a new query.

## Verification

The mounted review test activates the normal keyboard confirmation, receives a fixture response through the review client and then searches the completed sheet in light and dark appearances. It verifies a single match for the unprocessed same-named file, the unchanged execution totals, and stable Outcome and Close positions. The mixed-result test verifies original paths, receipt remainder paths and manual items using the same search indices. The fixture transport simulates the operation response.

All 19 focused XCTest cases and nine Swift Testing cases passed. The prepared app passed strict signature verification. Its helper passed five bound-scan smoke checks. Foreground use and resource measurements for this workflow remain open. The macOS console was locked during verification.
