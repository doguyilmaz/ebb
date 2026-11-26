# Read each consequence before confirming cleanup

Build **0.8.348 /594** gives the consequences of a mixed cleanup distinct, aligned lines immediately above acknowledgement. Existing Trash comes first when the same plan also moves new files to Trash. The footer shows the exact count of individually deleted items, how newly trashed items can be recovered and whether the reviewed cleanup tools will have Undo.

The previous build put these sentences into a single two-line paragraph. The mounted five-action fixture split the restore explanation across both lines. When the fixture included a cleanup tool and an unrecognized action, the tool lost its own name behind “Other actions”. The revised footer fits all four statements in the existing information area.

## Verification

- The actual 820 × 640 SwiftUI review was mounted in AppKit and rendered in both appearances. The new regression checks all four complete statements above confirmation, column alignment, spacing and stable list height and confirmation position in the expired state. The existing test that waits for expiry while the review remains open also passed.
- All 51 targeted XCTest cases and 20 targeted Swift Testing cases passed. The complete Swift Testing run passed all 317 cases in 64 suites. The last full XCTest run was on build 592.
- The 594 bundle passed strict recursive signature verification. Its packaged helper passed the bound scan, rescan, replacement refusal and explicit reselection checks. The previous 593 executable, helper and Info.plist matched their recorded hashes.
- These UI checks use fixture data and do not execute any cleanup. Spoken VoiceOver and foreground transition timing were outside this verification.
