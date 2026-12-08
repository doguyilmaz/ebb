# Keep the Clean up location view on return

Build 684 restored the inspector’s **Locations** tab after **Show selected** and **Back to filters**, then reset the location view to **All**, an empty search and **Size** order. The foreground fixture reproduced the reset while inspecting the protected copy of a same-named file. Two eligible files reappeared in the list alongside both protected ones.

Build 685 restores the location scope, search and sort with the inspected finding. Switching inspector tabs keeps those settings for that finding. An explicit location link in Overview opens the named scope with an empty search so every row promised by the link can appear. Picking a different item or accepting a different scan or results revision retires the earlier options.

## Verification

An isolated copy of the prepared build used its real bundled helper, four generated installers and a folder protection rule. With **Protected**, search `Studio` and **Name** selected, the table showed only `Downloads/Approved Masters/Studio.dmg`. The exact row and all three controls survived both the checked-selection round trip and Overview → Locations.

**Review this item…** opened an unapproved review with the complete finding. The helper confirmed the two exact Local copies paths proposed for Trash and both Approved Masters paths blocked by the protection rule. **Discard review** returned to the same protected result. The helper reported zero remaining plans, reviews and operations. The six generated payloads and two saved-scan files retained their SHA-256 hashes in each build's fixture.

All 35 focused XCTest and 45 Swift Testing cases passed. The regression checks cover a same-result reload, a different finding, and changing results with the checked selection open. The prepared app passed strict code-signature verification. Its helper passed the five bound-source smoke cases. Build 684 retained its executable, helper and property-list fingerprints.

## Scope

The view restores filters and order during the current app session. Scroll position, table-row focus and instrumented frame pacing are separate checks.
