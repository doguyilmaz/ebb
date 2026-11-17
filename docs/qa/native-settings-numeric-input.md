# Settings numeric drafts and stable validation

November 17, 2026. Source `fc392de`; comparison version **0.8.141 /387**. This fixes a reproduced editing defect and adds contextual recovery. It does not complete the wider Settings redesign or any of the seven parent workstreams.

## Reproduced defect

The original Old files field used SwiftUI's numeric value binding. An AppKit-hosted regression test set the visible field to `not a number` and delivered its text-change notification. The visible string stayed invalid while the state still considered the draft unchanged. The test failed before the fix and passed afterward. A separate updated test covers the low-space field through empty, invalid, out-of-range and corrected native text changes without replacing the field.

## Behavior

Old files and Space reminders now retain their input text. An engine-settings draft exists only when both fields parse as whole numbers within the engine's existing ranges: 1–3650 days and 0–100000 GB, where zero disables the reminder. Decimal Unicode digits are accepted without silently rounding fractional values; overflow, incomplete and out-of-range text remains visible and cannot produce a save request. Parallel worker bounds remain 0–64.

Invalid text marks the draft as unsaved and survives a settings refresh. Protection rules remain independently available for display/editing even while a numeric field is invalid. Discard restores the original settings. Correcting the values allows the existing save operation, which continues to accept only the confirmed server response.

Inline hints replace the existing helper text within a reserved two-line region, with an accessibility hint on each field. The fixed footer identifies the relevant category and exposes Show to return to the first invalid category; Save is disabled until the numeric draft is valid. Other server validation, permissions, service operations and save/cancellation behavior remain unchanged. In particular, this is not a client-side replacement for checking filesystem locations or size syntax on the engine.

## Verification

- **19 unique focused XCTest functions pass** across numeric editing, parser boundaries, draft/discard, settings refresh, protection editor, navigation, save/error/retry/connection replacement and layout suites.
- The save suite was then rerun with an additional exact-body assertion: three functions pass. This is a repeat subset, not 22 unique tests. Invalid drafts produce no writes; after correction, the single recorded `/settings` POST decodes to the exact corrected settings, retaining the edited root and protection rules.
- Both native fields preserve raw invalid input and field identity. Tests include Arabic-Indic/full-width digits, blanks, fractional input, negative values, maximum bounds and numeric overflow.
- The new same-host validation layout matrix exercises **32 changed states** across General/Scanning, 720/1112-point widths and both appearances. Native field frames stay equal; rendered footer action positions stay fixed through invalid and corrected input. The existing 16 page-layout states and 20 feedback states also pass. There are 44 final render artifacts; representative invalid states were visually inspected below.
- The first layout run detected a real four-point default Scanning overflow at 1112×704. Both paired rows were adjusted together to 96 points, preserving equal panel edges and room for the two-line hints; the no-outer-scroll assertion now passes. A separate apparent three-point footer-label movement came from OCR recognizing disabled text differently. The existing painted-ink helper verifies the same label's actual position without relaxing the geometric tolerance.

![General validation at narrow width](native-settings-numeric-general.png)

![Scanning validation at narrow width](native-settings-numeric-scanning.png)

These are AppKit-hosted component/state tests and rendered evidence. No real user preference was saved, no Homebrew command ran, and no service was changed. No live CUA interaction or frame-rate result is claimed for this checkpoint. Follow-up acceptance remains: foreground keyboard/pointer editing, Show navigation from another category, VoiceOver speech and physical frame pacing. The earlier CUA input-delivery problem remains a separate open gate; it is not evidence that these fields fail in ordinary use.

## Artifacts

Prepared comparison destination: `dist/native-refined/Prepared/0.8.141-387/ebb Refined.app`. Packaging/signature and artifact-preservation results are recorded in [native-settings-numeric-input.json](native-settings-numeric-input.json).

The seven-stream backlog remains authoritative in `docs/NATIVE-REMAINING.md`; broader Settings presentation, reference feature coverage and full-app audit are still open.

Release packaging and strict app/helper signatures passed; the linker retained its existing duplicate `-lobjc` warning. All **113 older comparison apps /565 tracked files** and the new package (**570 checked files**) retained exact hashes. Cleanup removed **174,125,056 allocated bytes /1,833 files** from the completed Go cache and intermediate renders. The single current Swift scratch at `/private/tmp/ebb-preferences-387-build` remains reusable for the next active-goal validation; use it instead of accumulating new scratch roots.
