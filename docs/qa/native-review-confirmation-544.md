# Cleanup confirmation and expiry

Build **0.8.298 /544** describes the consequences of a mixed cleanup at the confirmation. The footer names the count of permanent deletion targets, preserves the Trash recovery explanation and calls out permanent Trash emptying separately. Kept and manual entries contribute no deletion count. When an acknowledgement is required, its wording reflects the irreversible action.

| Before | After | Why |
| --- | --- | --- |
| A mixed review called the permanent targets “Other actions”. | The footer states the number of permanent deletion targets and any other irreversible outcomes. | The consequence is visible beside the confirmation, including when the target is farther down the list. |
| An open review could keep rendering its original state past the deadline. | An expiry message appears in the same footer. Confirmation and acknowledgement are disabled while files and recorded paths remain inspectable. | The user can close the sheet and prepare another review from the selection. |
| The native execution entry point could send an approval request for a review already past its local deadline. | The native client checks the deadline before approval and again before execution. The helper retains its existing expiry checks. | A stale activation is rejected before it starts the expired operation. |

## Verification

- Two regressions failed on the previous source and passed with this change. A mounted 820 × 450 sheet reached its deadline with the confirmation and list heading in the same positions. The native store sent zero approval or execution requests for an expired plan in either local or client-approval mode.
- The 820 × 640 mixed review rendered in both appearances with same-named files in different folders, visible action columns, exact deletion count and readable confirmation copy. The summary tests cover a blocked deletion, a manual item, multiple permanent targets, emptying Trash, tools and an unrecognized action.
- The isolated release app opened the real Clean up flow from Storage. The packaged helper prepared one Trash move for `Draft package 01.dmg` and one permanent deletion for `Transient Preview.cache`. The confirmation stayed disabled until the checkbox was checked. Checking it kept the review unapproved on the helper. Details exposed the exact permanent target and hid the confirmation. Escape restored the checked acknowledgement. Discard preserved the original two selections.
- The recorded 21-step walkthrough passed twice in succession. The saved scan metadata and all three owned payload hashes matched before and after. The helper reported zero active reviews and zero operations after discard.
- The full Swift run passed 958 XCTest cases and 303 Swift Testing cases, with seven opt-in skips. The selected-folder integration passed separately against the packaged helper, including guarded PNG/PDF previews, exact keeper review, Trash and Undo on owned files.
- The helper's bound-source smoke test and targeted Go expiry and discard tests passed. The previous prepared app's binary, helper and property list matched their saved hashes. Strict signature verification passed for the prepared app and its isolated QA copy.

Expiry timing was exercised in the mounted native sheet and server tests. The foreground walkthrough exercised the unexpired mixed review. Spoken VoiceOver and physical frame pacing remain open.
