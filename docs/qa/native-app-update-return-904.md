# Returning to a Homebrew app after an update

Build 0.8.658 (904) shows the selected app’s latest recorded Homebrew result in its inspector. When the most recent operation affected a different app, the footer names that app and opens its result. The existing session history scopes results to the Homebrew installation and package identifier.

The regression fixture reviewed updates for two apps. The first inventory confirmed a version change from 1.0.0 to 2.0.0. The second app stayed at its original version. After a fresh inventory read and a visit to Library, the first app’s inspector still showed **Last result · Updated** and the footer linked to the second app. The fixture exercised the native review and inventory state with an injected performer. It did not modify installed packages. [Selected app after returning](../../dist/native/Comparisons/903-904/app-updates-return-to-earlier-app.png).

An installed app that is already current can be absent from an Updates search. **Search all managed apps** widens the search with the text intact. **Clear search** keeps the current filter. Homebrew’s package browser offers the equivalent actions. The mounted checks cover an installed match outside Updates and a query with no matches in the wider inventory. [Earlier empty search](../../dist/native/Comparisons/903-904/before-search.png) · [Search recovery](../../dist/native/Comparisons/903-904/app-updates-search-outside-scope.png).

## Native list and layout checks

The Homebrew table contained 2,001 packages and Apps → Updates contained 2,000 managed apps. At 345 × 380 points, the test jumped between opposite ends eight times in each mounted table. Every selected record entered the viewport. AppKit reported a peak of six realized row views in each table. This measures row creation during the tested jumps. Display frame intervals and long-session memory growth remain open.

The focused run passed 11 XCTest cases and 44 Swift Testing cases, including progress, cancellation, filtered lists, and verification of an earlier result. The workspace geometry checks rendered both appearances at 900 and 1,112 points across idle and active states. The prepared app passed strict recursive code-signature verification.

## Packaged performance

On Mac14,9 with macOS 26.7.1, three fresh launches after a warmup opened the same saved 28-file scan. The workspace mounted at a median of 370 ms (364–376 ms). This milestone comes from the view lifecycle. The desktop and helper had median idle physical footprints of 40.55 and 8.22 MiB. Over each three-second idle window, median CPU time was 0.11 ms for the desktop and 0.00 ms for the helper. Both had zero attributed bytes read or written in those samples. The generated workspace retained its fingerprint and the helper exited after each quit. [Startup and resource samples](../../dist/native/Comparisons/903-904/startup.json).

Three alternating pairs of packaged helpers scanned the same 55,032 generated files in 279 directories after a warmup. Build 904 completed the CLI full scan and save in a median of 102 ms, using 0.20 s of CPU and a peak physical footprint of 11.95 MiB. The equivalent build 903 medians were 103 ms, 0.20 s and 12.25 MiB. These are warm filesystem measurements. The update UI changes do not account for a scanner speedup.

Build 904’s unchanged refresh through the local service took a median of 183 ms, including waiting for the service to report completion. The refresh reproduced the saved tree fingerprint. All samples identified the 16 exact duplicate groups, moved only the reviewed extra copies to the fixture Trash and restored their original contents. [Scan, review and restore samples](../../dist/native/Comparisons/903-904/workload.json).
