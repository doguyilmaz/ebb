# Duplicate review keeps one selection through preparation

Build **0.8.455 /701** binds the Compare and Groups review actions to the result, filter, keeper, skipped matches and individual copies left in place that produced the visible review scope. A stale action is rejected before sending its request. If the draft changes while the helper prepares the review, the app retires the old request and discards any plan returned from it.

## Compare 700 and 701

Use an exact-match fixture with three copies. Pick a keeper, leave an extra copy in place and review the last copy. When the helper is held during preparation, change the result filter. In 701 the earlier plan stays closed. Open the current review and inspect the exact file path before approval. In the normal case, the excluded copy and the keeper both stay outside the targets.

## Verification

The held-health test changes the filter before the plan is sent and observes zero plan requests. The held-plan test re-includes an excluded path after sending the request. The older request contains only the intended target, and its valid response is discarded on arrival. A separate test rejects a stale keeper choice at admission.

All 30 focused XCTest cases and nine Swift Testing cases passed. The Go duplicate and cleanup suites passed without test-result caching. The prepared app passed strict signature verification and five bound-scan smoke checks. Its bundled helper independently verified exact PNG and PDF previews, the reviewed target set, and byte-for-byte Trash and Undo on owned fixtures. Foreground pointer and frame timing remain open.
