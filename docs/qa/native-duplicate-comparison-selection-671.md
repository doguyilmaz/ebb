# Follow the compared copy in All copies

At the `0.8.423 /669` source revision, stepping to the next extra copy changed the comparison card while the native list kept its earlier selection. An offscreen destination stayed offscreen. The regression reproduced both outcomes in a mounted 120-copy outline.

Build `0.8.425 /671` carries the exact comparison path into All copies when the user steps between extras, follows a filter match or returns from Groups. The existing native outline selects the requested row and reveals it only as far as needed. A fully visible row keeps the current scroll origin. Pointer scrolling and unrelated review changes can leave the comparison offscreen. A replaced result clears the pending path.

The first implementation selected and revealed the row but left the **Compared** marker stale in an AppKit cell cached offscreen. Updating both affected materialized cells fixes the marker without reloading the outline. The same test verifies that the keeper and an explicitly excluded extra stay outside the review scope. An additional native handoff assertion checks that Groups opens Compare with the same exact row selected.

The prepared 670 trial passed the direct coordinator test, then failed its foreground replay. The card changed while the outline stayed scrolled to the earlier rows. The final view passes the displayed card path to the outline so the row update follows the actual comparison and can reject a request for another card. A mounted Compare test changes the card and verifies the existing outline selects, reveals and marks the requested row without directly calling the coordinator.

All 56 focused XCTest cases passed on the final revision. They cover comparison, disclosure and scroll, filtering, review presentation and exact verified requests.

## Prepared app replay

The verified packaged helper found one exact match with 32 identical PNGs on an owned saved scan. The prepared app kept **Archive 00** as the keeper. The replay cleared **Review copy** for **Archive 01** and scrolled All copies to **Archive 15–17**. **Next comparison copy** showed **Archive 02** in the card and brought its selected **Compared** row into view. Switching to Groups and using **Compare selected match** selected that same path in both views. The comparison-side preview loaded the 1024 × 512 PNG.

The actual unapproved review contained exactly 30 proposed Trash paths and the two recorded paths that would stay in place. Discarding the review left no pending plan. A subsequent **Compare filter match** action selected and revealed the exact **Archive 30** row and retained the 30-copy review draft. After quit, all 32 PNG fingerprints and both saved scan fingerprints matched, and the fixture Trash was empty. Strict signature verification passed on 669 and 671. The replay checks visible and accessible states. Display frame timing and VoiceOver use remain open.
