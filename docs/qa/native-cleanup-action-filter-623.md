# Clean up action filter, build 623

Each proposed action in the Clean up summary filters the findings outline to exact matching rows. The action and a clear control appear above the list. Summary counts still describe the current search, safety and category scope, so the other actions remain available as filters. **All actions** clears just the action filter. **Show selected** opens the checked draft across actions, and **Back to filters** restores the earlier action and inspector.

When checked findings sit outside the visible list, **Review all N** names the complete selection. The request uses those finding IDs and the scan that produced them. The resulting review lists the real actions and exact paths for confirmation.

## Verification

- 45 focused XCTest cases and 43 Swift Testing cases pass. Tests cover Trash, permanent, app tool, kept and ignored findings, including the older personal-file label and mixed protection. The mounted light and dark renders at 1112 points show the active action, visible item count and the full-draft review label within the workspace. A 10,000-finding outline test verifies virtualization and restores scroll when the action filter clears.
- Two consecutive Argent runs pass all 50 executable checks in a 61-step acceptance scenario. In an isolated AppKit window with the production workspace, three checked findings span three different actions. The permanent filter shows only the build. **Review all 3** prepares all three IDs from the current fixture scan and exposes the exact build, cache and index paths in the review. **Review later** returns to the same filter. A second trip writes a separate action filter inside the checked view and **Back to filters** restores the original permanent filter. The fixture accepts review preparation only and does not execute file actions.
- The real helper from build 623 passes five bound-scan checks. A separate owned two-finding scan sends exact IDs for permanent deletion and Trash. The helper prepares exactly those two paths and actions. After discard, the selected cache, installer and unrelated document hashes match.
- The signed build 623 bundle passes strict signature verification. The build 622 executable, helper and bundle metadata match their saved hashes.

## Coverage limits

Both acceptance runs reported a small redraw after jumping to the tools group. The exact location and the next control were reachable. Spoken VoiceOver and frame pacing need separate checks. On the narrow layout, the list's secondary line can abbreviate “Delete permanently” when the safety category shares that line. The active filter, summary and confirmation display the full action.
