# Follow the matching duplicate copy

Build **0.8.302 /548** compares the kept file with another copy that matches the active path filter. Previously, when the first filter match was already kept, Compare could open a copy from an unrelated folder. The match list still uses the first matching path as its label, and the comparison uses the first matching path distinct from the keeper. Manually opening a different copy exposes **Compare filter match** in the same toolbar. Returning to the filter preserves the keeper and the match's review inclusion.

## Verification

- The mounted regression uses two matching delivery paths and one unrelated archive path with a long Unicode PDF name. Before the change it opened the archive path when the first delivery path was kept. It now checks the displayed pair, copies-list marker, viewport geometry and return to the filter after an explicit comparison.
- The signed native fixture uses two current Masters files and one Cold Archive file with identical bytes. The foreground flow verified the second matching Masters path, opened the archive with **Previous comparison copy**, then returned to Masters while the review checkbox retained its frame. The packaged helper proposed exactly the two extra paths and retained the original Masters file. The flow discarded the review without approving it. Five consecutive 27-step replays passed, including Escape from the enlarged comparison and returning from Groups. All seven payload hashes and both saved result identities matched, with no remaining review or operation.
- The full Swift suite passed 962 XCTest and 303 Swift Testing cases. Seven opt-in XCTest cases were skipped. The packaged-helper selected-folder integration passed separately with guarded PNG/PDF previews, exact keeper selection, Trash and byte-for-byte Undo in an isolated fixture. The earlier build 547 binary, helper and property-list hashes matched.

## Filter cost

Separate debug runs measured cold projection medians before and after the change with 2,000 two-copy groups. Space ordering measured 22.63 to 27.49 ms, name ordering 35.96 to 40.48 ms, and copy-count ordering 10.29 to 13.24 ms. Finding a second distinct hit adds work to the initial filtered projection. The application uses its existing worker for this fixture size. One thousand cached reads measured 1.303 to 1.279 ms with one projection build. These measurements cover projection work. Physical frame pacing and spoken VoiceOver still need live measurement.

## Escape closes the front panel first

Build **0.8.303 /549** gives Scan details priority over the exact-comparison shortcut while the panel is visible. This addresses a reproducible layering bug in 548. With Scan details open above the enlarged comparison, Escape restored the comparison rail and left the panel open. A popover-only shortcut still let the workspace shortcut win. The shipped change uses the shared presentation state to register each shortcut only when its layer can handle Escape.

- In the release fixture, open **Duplicates**, then **Enlarge comparison**. Click the titlebar scan summary and confirm **Check for changes** is available. Press Escape and confirm the scan action is gone and **Restore comparison layout** is still available. Press Escape again and confirm **Matching files** and **Enlarge comparison** are back. Then open **Groups**, select the Harbor group and return to Compare. This 18-step recording passed twice against the release app. A separate 6-step Storage flow verified that Escape dismisses Scan details and a second Escape leaves it closed.
- The 27-step filter/review flow also passed against 549. The seven payload hashes and the two saved result identities remained consistent, with no remaining review or operation. The 549 helper passed the isolated Trash/Undo integration. Strict signature verification passed, and the 548 property list, executable and helper hashes matched. The full 549 Swift run passed 962 XCTest and 303 Swift Testing cases with seven opt-in skips.

These runs intentionally opened Scan details to test dismissal priority. The single unexpected popover appearance recorded in build 547 remains a separate observation. The keyboard check covers the exact comparison and Storage; priority against other expanded workspaces remains to be checked.
