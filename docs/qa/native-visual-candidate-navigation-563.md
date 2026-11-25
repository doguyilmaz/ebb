# Navigate visual comparison candidates

Build **0.8.317 / 563** provides Previous and Next candidate controls above the paired previews in Similar images and Similar PDFs. Each step follows the visible search results. Returning to the result list reveals the current candidate, and the reference remains pinned. PDF candidates share the current page, with a reserved slot for the largest-change shortcut.

| Before | After | Why |
| --- | --- | --- |
| The enlarged pane hid the only candidate picker. | The header shows the candidate's position and offers previous and next actions in either layout. | You can inspect more versions at the larger size. |
| Restoring the list showed the first rows even with a late candidate selected. | The native rail scrolls the active candidate into view. | The preview and list point to the same file on return. |
| PDF candidates with a largest-change shortcut took extra toolbar space. | The shortcut appears in a reserved slot. | Candidate and page controls stay in place as you step. |

The comparison and the native table share a cached path index for the current result and query. Stepping between paths reuses that index. A new filter or result retires actions from its predecessor. Visual similarity remains a display-only comparison.

## Verification

On 562, the mounted 2,000-candidate test reproduced both the missing position label and the offscreen selection after restoration. The updated test exercises a step while enlarged and verifies the destination row is selected and visible. The list still realizes fewer than 30 native cells in the scoped layout. Separate tests verify filter boundaries, stale actions, and the PDF header across the first two candidates in light and dark appearance.

The foreground AppKit fixture used production desktop views and the signed helper's guarded image catalog over 141 owned PNG files. On 562, the comparison showed candidate 110 while restoring the list displayed rows 1 through 5. On 563, an enlarged step to candidate 111 revealed the exact `Coast edit 132.png` row when the list returned. A further step in the visible list revealed candidate 112, `Coast edit 092.png`. Escape from the enlarged comparison also restored that row. The 22-step flow passed twice.

The 16-step PDF flow used four three-page documents. It moved to page 2 in both panes, changed candidate, and kept page 2. The largest visual change shortcut then took both documents to page 1. Restoring the list retained candidate 2. All 145 foreground fixture file hashes matched, and the helper recorded no global scan, review or operation.

The prepared 563 app passed strict signature verification. Its exact helper passed both native photo and PDF workspace integration probes and the bound-source recovery smoke test. The full Swift suite passed 975 XCTest and 307 Swift Testing tests, with seven optional XCTest cases skipped. The recorded 562 desktop binary, helper and Info.plist hashes matched.
