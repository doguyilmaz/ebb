# Keep verified previews open when the exact search changes

November 28, 2026. Signed builds **0.8.559 / 805** and **0.8.560 / 806**.

Build 805 cleared opened previews when a new exact-search result arrived. The native file chooser and search button reproduced this in both directions between all files and one reference file. The PNG previews closed and the PDF previews lost the open second page even when both searches verified the same copies. The display capture showed the prior images during progress and blank preview surfaces when the new result arrived.

Build 806 carries already opened bitmaps whose path, byte count, modification time, file stamp and content digest agree in both results from the same verified search root. The cache records them under the new result and drops retired requests. The existing eight-image and 32 MiB limits still apply. A mismatched, missing or unverified proof clears the affected entry. File operations still require the engine’s separate verification and approval flow.

## Live verification

Both signed packages ran with isolated saved scans and authored fixtures. Each run opened both previews, selected the exact original through the macOS file chooser, pressed Search with options, and then cleared that reference and searched all files. The helper's saved result confirmed the scope and all three known paths. File hashes and modification times matched after the run. The light PNG and dark two-page PDF sessions used a 1200 × 792-point window. The window bounds and the comparison remained in place in both directions.

The 806 display-region stream retained the two known image colors in all 16 distinct captured change frames across the four transitions. Settled accessibility and full screenshots show both previews. Both PDF panels stayed on page two. The samples cover the actual native chooser and search actions with these fixtures. Physical refresh pacing, other comparison sizes and broad-library rendering remain open.

[Signed build comparison](../../dist/native/Comparisons/805-806/comparison.html) · [Display-frame observations](../../dist/native/Comparisons/805-806/transitions.json)

## Correctness and cost

Regression tests use the same bitmap instance across both mode changes, without another preview read. They cover restoration of the open PDF page, a changed inode or content digest, a removed copy, an unverified result, a different root, and a late response from a retired result. The full run reported 1,233 XCTest cases with eight conditional skips and zero failures, and all 373 Swift Testing cases passed. The opt-in native-store run against the signed 806 helper verifies targeted search, guarded PNG and PDF previews and exact fixture Trash and Undo. [Swift results](../../dist/native/Comparisons/805-806/swift-verification.txt) · [Native-store evidence](../../dist/native/Comparisons/805-806/native-store.json)

The in-memory proof search was also measured with the matching pair at the end of a synthetic 250,000-group result. Filtering unrelated digests before visiting copy paths brought the median from 32.3 ms in the first implementation to 14.6 ms in the final implementation. Each separate run took seven measurements after one warm-up while other package builds were active. The timer covers the cache update alone. [Raw measurements](../../dist/native/Comparisons/805-806/cache-proof-measurement.json)
