# App removal: initial selection and discovery evidence

Source `05f5605`, November 16, 2026. A selection-policy refinement, not a demonstrated data-loss vulnerability or a complete ownership audit.

Previously `AppInspectionState.accept` started with every eligible `removablePath`. Thus a measured name-only association could be checked automatically even though its own explanation correctly said that a name match does not establish exclusive ownership. Saved disk-size inventory also lacked per-location discovery evidence while starting with all eligible files selected.

`AppFileInventory.initialSelection` now separates starting choices from eligibility:

- A live installed-app check initially includes its exact selected application and eligible data with a recognized identifier/documented-location relationship.
- Name-only, unrecognized and absent relationship evidence is not initially selected. Another path labelled as an application cannot enter the default selection in place of the selected bundle.
- Shared, uncertain, unmeasured and otherwise ineligible locations remain excluded by the existing inventory rules.
- An absent-app check starts empty. A saved size inventory initially selects only its eligible application bundle because it has no per-location discovery proof.
- Explicit user choices and existing selection/reset shortcuts remain available. Rechecking preserves an edited selection only while each target is still eligible. It does not add newly discovered files or reapply default choices over the user's edits.

The file-evidence popover explains the default for name-only, unrecognized and saved-scan associations. Backend discovery, review grants, approval, fresh filesystem validation and execution policy are unchanged. Identifier/documented evidence is not a blanket exclusive-ownership guarantee; the existing review still matters. The source coverage gaps in `native-app-reference-coverage.md` remain open.

## Verification

- `/tmp/ebb-initial-selection-tests.log`: 37 XCTest functions passed. Includes initial/live/refresh/absent/saved-inventory choices, retained native rows, held-request cancellation, evidence rendering, filtered selections and the kept-file inspector.
- `/tmp/ebb-selection-library-tests.log`: seven native outline lifecycle tests and six library behavior tests passed. Explicit choices, missing/shared/protected pruning, view teardown, scroll position and virtual table reuse remain intact.
- Authored fixtures verify that a name-only location stays eligible but unchecked, an explicit choice survives recheck, and later shared status removes it from selection. Unknown evidence and a second application path cannot enter initial choices.
- The 10,000-row library fixture retained seven native cells and performed no full reload during 200 status updates. This structural result is useful; its timing is not presented as whole-app performance acceptance.

No real application or user file was removed by these tests. The separate owned-helper Trash/Undo run is recorded with the final package evidence.

The same source checkpoint also prevents a detached kept-file representable from accepting a new captured binding. Earlier native teardown tests remain passing.
