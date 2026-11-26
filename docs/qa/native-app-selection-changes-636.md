# Inspect changes to an app removal draft, build 636

Apps and Left behind link the cleared-selection count to a read-only panel inside the same workspace. Each entry shows the recorded location and its reason. Locations can be searched by path or reason, and each full path is copyable.

The panel uses the earlier selection and the latest inspection report. A missing row says that the new check did not list it. A protected row uses the reported reason when available. Changed app details, changed file evidence and unavailable identity comparisons have different explanations. Review continues to use the current selection after the existing revalidation.

## Verification

- The recheck fixture preserves a checked cache and identifies five earlier choices that were cleared. It exercises changes to file metadata and application association, an unverified older response, a location that disappears from the report and a shared file that becomes ineligible. A subsequent app metadata change clears the remaining choice with its own explanation.
- The embedded panel tests show the exact path and reason, then return to the same native table, selected row and scroll offset. The 569-point Left behind layout exercises two long, same-named paths in light and dark appearances.
- The 513-location fixture originally moved the search field five points when results narrowed. The final layout keeps the field at the same position and size for all locations, a search with 256 matches and a search with no matches. Both header actions and the count remain readable.
- The full Swift run passes 1,064 XCTest cases and 325 Swift Testing cases, with 7 XCTest skips. The opt-in native observation store case passes separately against the packaged helper.
- The final build passes strict app signature verification. Its helper passes all 16 app inspection, same-size replacement, review, Trash and exact-byte Undo checks in an isolated temporary home. Build 635's app executable, helper and bundle metadata match their earlier checksums.
- The native observation store integration exercises a real helper, a disposable installed-app fixture, FSEvents, retention of an unchanged selection and data-only Trash and Undo. Foreground input, VoiceOver and focus timing remain open for this panel.
