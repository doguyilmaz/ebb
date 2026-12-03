# Returning to a Homebrew result

Build 0.8.675 (921) adds **Recent results…** to the Homebrew footer when at least two packages have results in the current installation. The view shows the latest result for each of up to 32 packages during the current session. A package can still be inspected after removal. Where package names coincide, the list includes the package kind and qualified token. A single-package session retains the existing result shortcut. [Captured appearances](../../dist/native/Comparisons/920-921/results.html).

Previously the state retained earlier package records, but the Homebrew footer could only open the most recent one. Older removals could no longer be selected in the inventory. A subsequent inventory read also cleared the current error text. The native result now retains the diagnostic. Rechecking an interrupted or failed operation updates the observed result while keeping its reported error. A new command has its own record. Selection checks both the installation and the specific retained record, so a superseded result cannot redirect the inspector. A failed outcome names the requested operation. A cancelled operation without a verified change uses a neutral status icon.

## Verification

The affected suites passed 62 XCTest cases and 69 Swift Testing cases. The new regression uses two package records. It covers removal, a failed pin, read-only verification, diagnostic retention, navigation to an absent package, rejection of a superseded result and preservation of the mutation count. Mounted checks cover the result title, removal, error disclosure and dismissal at 584 × 374 pt in both appearances.

A separate macOS executable linked the debug production views and store to an injected executor. It removed one fixture package, reported a pin failure for the other, then re-read the inventory. The accessibility replay opened the footer control, expanded **Reported error**, read the original diagnostic, opened the removed package, confirmed its absence, reopened the results and dismissed the sheet. All package operations in these acceptance checks used synthetic inventory. [Observed interactions](../../dist/native/Comparisons/920-921/interaction.txt).

One fixture process opened and closed the native sheet 25 more times. Physical footprint after the first close was 47.3 MiB, 47.4 MiB after the fifth and 45.1 MiB after the twenty-fifth. Each sample followed dismissal and a 200 ms settling interval. This covers repeated viewing of two records. Large live Homebrew operations and system-wide memory pressure are outside this workload. [All 25 samples](../../dist/native/Comparisons/920-921/results-lifetime.json).

The locally signed release passed strict deep signature verification. A warm-up and one measured launch opened the saved workspace using copied fixture data. The launcher verified the input fingerprints and that the helper exited after each quit. [Packaged launch](../../dist/native/Comparisons/920-921/launch.json).
