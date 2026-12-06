# Find apps from installers

Build **0.8.364 /610** adds **Find apps from installers…** to the Apps library source menu. Search opens in the right pane and leaves the library list mounted. It reports progress, supports cancellation, and puts verified candidates beside the paths that distinguish them. Apps already in the live library stay out of the results. Opening a candidate uses the existing app inspection and checks its identity against the fresh catalogue.

Installer records cover third-party packages on the startup volume with paths into `/opt` or `/usr/local`. The bounded reader checks the package directory first and reads structured macOS installer exports only where that directory can overlap the search scope. The install base is combined with the recorded payload path. Paths inside a nested bundle lead to the outer app. Display requires a current, no-follow bundle metadata read and a regular main executable with execute permission. A missing or unreadable path is counted separately. The result provides catalogue intake only. Cleanup decisions still use the existing inspection and review proof.

The same two roots and third-party scope appear in Mole's receipt-based finder. ebb uses structured paths and current bundle checks for this user-invoked search. [Mole source](https://github.com/tw93/Mole/blob/ee7be609c70a568d7bc386b1442963f47c6a33ed/lib/core/pkg_receipts.sh#L12).

The discovery runs up to four package queries at a time. Each receipt has a bounded runtime and output. The overall query deadline is 12 seconds. Reaching a limit or failing to read an in-scope receipt leaves partial results visible. Demo does not offer this search. Detection on other volumes, other custom roots, receipt-wide related file ownership, and removal coverage remain open.

## Verification

Three checks using the actual Swift reader on this Mac returned the same outcome. The reader evaluated 70 of 81 third-party records, found one currently verifiable app and counted one unverified historical path. It reported a partial result in all three runs. Wall times were 6.575, 7.605 and 7.039 seconds from search to result. These are interactive search timings taken during the build and test work. The catalogue and initial window never start this query.

An owned fixture covers install-base and payload joining, localized paths, nested bundles, duplicate records, missing and linked paths, unrelated prefixes, receipt and volume mismatches, and cancellation. The fresh-catalogue fixture refuses a replacement with a different bundle identifier at the same path and retains the previously selected app. A regular pending app-open request still survives connection initialization.

At 605 × 360 pt, mounted AppKit rendering shows the partial status, candidate name, path and action with one native overlay scroller in both appearances. The already listed app stays hidden, and the retry and close controls stay visible. Foreground pointer and keyboard replay remains open.

The signed 610 app passed strict deep verification. Its bundled helper passed the bound-scan and replaced-source smoke. The owned app inspection smoke used a bundle under a custom vendor path. The default catalogue omitted it, adding the explicit path loaded it, and a fresh inspection matched its catalogue identity. Fixture-only removal and Undo restored the exact bytes. A second app with the same identifier caused the preferences, container and browser registration to stay kept. The 609 desktop, helper and Info.plist fingerprints match the earlier package.

The full serial Swift run passed across 1,049 XCTest cases with seven optional skips and no failures, plus all 321 Swift Testing cases. A separate signed arm64 and Universal fixture passed the shared bundle metadata reader check.

After all owned jobs exited, cleanup removed 1,796,993,024 allocated bytes from this run's temporary builds and verification. Both prepared comparison apps remain available.
