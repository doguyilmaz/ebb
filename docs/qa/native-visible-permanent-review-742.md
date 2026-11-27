# Keep permanent actions visible before confirmation

Build **0.8.496 /742** keeps the prepared action list intact when a user searches in a review. If that search hides a runnable permanent deletion or an Empty Trash action, the footer shows the number of hidden actions and offers **Show all to continue**. The confirmation control pauses until the filter includes all permanent actions. The confirmation handler checks the current filter again when invoked. Hidden Trash actions still appear in the full-scope count.

The shared review applies this behavior to local cleanup and reviews opened for a client. Protected or manual rows are classified as kept and do not hold up confirmation. Existing acknowledgement and eligibility checks continue to apply when the search is cleared.

## Compare builds 741 and 742

Use the same mixed review with at least 13 rows, one item to move to Trash and a separate item to delete permanently. Search for the Trash item by name. The previous build reported the wider scope beside an available confirmation control after acknowledgement. In 742, the permanent action must reappear before confirmation is available. Search for the permanent action by name to check that hiding the Trash rows alone leaves the control available. Discard the review to end the comparison without changing the test files.

## Verification

The 38 focused XCTest cases passed. The fixtures cover a protected original, a permanent action that empties Trash, an empty search result and a 2,048-item search whose result is still pending. The first render showed the longer button label clipping the permanent-deletion count. The shorter count now fits alongside the button in both 820 × 640 point appearances. [Open the mounted sheet captures](../../dist/native/Comparisons/741-742/review.html).

The prepared bundle passed strict local signature verification. Its helper passed 17 isolated Apps checks covering inspection, review, reset, removal, Undo and removal references, plus six checks for bound locations, scans and duplicate searches. The search change was verified in mounted AppKit tests. The helper checks use temporary test data.
