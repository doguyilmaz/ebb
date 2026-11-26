# Installer receipts in App details

Build **0.8.363 /609** adds **Installer receipts** to Apps → App details → Details. The lookup starts when the disclosure opens. Its result names the checked locations and the time of the check. A partial response names the missed location directly, an unreadable response offers a retry, and a complete empty response states that no installer receipts list either location.

The reader checks the current app bundle and its `Contents/Info.plist` using macOS `pkgutil --file-info-plist`. It opens bundle metadata through the same no-follow descriptor checks as the architecture inspector, confirms the selected identity, and rechecks the descriptors before returning. The reported package identifier, version, installation date and paths describe installation history. The cleanup review verifies current files independently.

The reader checks two fixed paths, uses one bounded macOS call per path, and does not run in Demo. The app does not query the receipt database on library entry. Package-wide discovery of apps in custom install roots, additional receipt volumes, and related-file discovery remain open. Mole's receipt-based catalogue expansion is a separate capability. [Mole source](https://github.com/tw93/Mole/blob/ee7be609c70a568d7bc386b1442963f47c6a33ed/lib/core/pkg_receipts.sh#L12).

## Verification

Six owned runtime cases cover matching both paths, consolidating repeated entries, distinguishing partial and empty results, rejecting a replaced or stale bundle, rejecting malformed metadata and cancelling an in-flight lookup. No cleanup operation is part of the fixture.

The actual reader completed five checks each for Microsoft Word and Google Chrome on this Mac. Both paths answered for all ten samples. Neither app had a matching receipt for those paths. Median elapsed time for the two queries and bundle revalidation was 193 ms. Samples ranged from 140 to 745 ms, with the highest time on the first Word check. These are host-specific read measurements during the build and tests. Positive and partial results are covered by owned fixture responses.

The final 19 focused tests passed. They cover the bounded native scrolling area, the rendered partial result in light and dark appearance, zero reader calls when collapsed or showing earlier or Demo data, and the shared metadata reader against an authored signed universal fixture. The broader pre-refinement run exercised 1,042 XCTest cases with seven optional skips. Its single failing test case was the new receipt layout test. The final targeted run passed after mounting it on the same background as App details and accounting for subpixel rounding in the optical text bounds. The broader run also passed all 321 Swift Testing cases. Foreground pointer and keyboard replay of this disclosure remain open.

The final prepared app passed strict deep signature verification. Its bundled helper passed the bound scan, rescan, missing-source recovery and replacement smoke. The build 608 executable, helper and Info.plist matched their original fingerprints.

Cleanup removed 1,834,844,160 allocated bytes from this run's build, test, and capture scratch. Both prepared comparison apps remain available.
