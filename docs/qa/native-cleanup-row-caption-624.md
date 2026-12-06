# Clean up row captions, build 624

The finding places the proposed action directly below the item name. Permanent deletion uses the warning color. The safety category or protected-location count sits beside the action when both fit, and below it in a narrower row. The action keeps the same baseline and the size stays aligned with its column.

The action filter shows the recorded size. **Show selected** switches the same row to its reviewable size, excluding protected locations. The switch refreshes the size even when the visible findings and outline structure are identical.

## Verification

- All 45 focused XCTest cases and 45 Swift Testing cases pass. An AppKit cell test verifies that the warning fits at widths of 208 and 338 points and that its baseline stays fixed while the safety context moves. A mounted outline test switches the same partly protected finding between the action filter and checked view, verifies the two sizes and keeps the row highlighted.
- A follow-up run passes 19 XCTest and 11 Swift Testing cases. The earlier full-suite attempt exposed a stale app-inspection test fixture and was stopped. The fixture now supplies the observed identity required to keep the explicit selection after a recheck. The follow-up also verifies that the same location loses selection when marked shared. A fresh full-suite run remains due.
- The light and dark workspace renders at 1112 points show the complete “Delete permanently” and “App-generated” captions inside the finding row. Vision verifies both strings from that row’s pixels.
- The packaged build 624 helper passes all five bound-scan smoke checks. These cover saved scan identity, home-relative findings, a returning folder, rejection of a replaced folder and an explicit fresh selection.
- The build 624 bundle passes strict signature verification. The build 623 executable, helper and bundle metadata match their saved hashes.

## Coverage limits

Argent opened the permanent and Trash filters in an isolated AppKit fixture and observed the full permanent-action caption and the 72 MB recorded size in the outline. The Mac locked before the checked-view transition could be confirmed in the running window. The mounted outline test exercises that transition separately. Frame pacing and spoken VoiceOver require separate measurement.
