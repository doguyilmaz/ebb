# In-pane storage discovery details

November 17, 2026. Source `c0d6f45`, prepared **0.8.135 /381**. Scoped live acceptance passed; all seven parent workstreams remain open.

Details now uses the existing 300-point content area inside the 740×548 location chooser. The location list remains mounted, disabled, hidden from accessibility and excluded from pointer interaction while details are visible. Its selected location and scroll position can survive the round trip. The footer exposes Back to locations with the cancel keyboard shortcut; Escape returns to locations before a subsequent Escape dismisses the chooser. Scan is disabled in Details. Choose folder remains available. Refresh that clears discovery issues returns to locations. There is no overlay, resize animation or nested popover.

The reasons, exact paths, selectable text, original-folder guidance and discovery-limit notice remain available. Long issue/error content scrolls within the content area. No scan identity, source eligibility, file reading or removal policy changed.

## Component verification

Twenty-four focused native XCTest functions pass with zero failures/skips: StoragePicker, StorageDiscoveryLayout, ScanFeedback and ScanDetailsLayout. New rendering checks exercise shortcut-only, 80 issues plus a discovery limit, limit-only and long error states in both appearances. The chooser dimensions, heading/actions and scrollers remain bounded; the last issue and discovery-limit notice are reachable without moving the footer. OCR containment allows one point for subpixel glyph edges; the first exact-edge assertion failed by 0.34 points, while the actual text was inside the visible content area.

The offscreen post-scroll capture still omits the unchanged top heading, as the earlier 378 component capture did. This is not accepted as proof of complete live painting, and no speculative clipping/timer fix was added. The packaged live check below shows the heading and final list content together; the offscreen capture discrepancy is retained as a testing limitation, not a claimed global paint fix.

## Live verification

CUA operated an isolated copy with the exact packaged helper and an owned LocationDisk fixture. The real catalogue reported 64 discovered folders, seven shortcut issues and a discovery-limit flag. These are generated local folders, not actual cloud-provider availability tests.

- Details opens entirely inside the same 740×548-point chooser. The retained disk/folder buttons disappear from accessibility while the issue list is visible; Scan is disabled. The original-folder hint and full issue paths remain readable.
- Scrolling to the end shows the final MEGA shortcut and discovery-limit notice, with the Location details heading, main chooser header and footer still visible. No right-edge clipping occurs.
- First Escape returns to locations without dismissing the sheet. Its scrollbar value is exactly 0.233523611831863 before/after. A second run selecting the owned Provider 18 keeps that selection and its scrollbar value 0.2753363634225655. Scan becomes available only on returning to locations. Second Escape closes the sheet.
- Removing the seven exact owned symlinks and six empty owned provider directories eliminates catalogue issues/truncation. Their target and fixture-file hash remain unchanged. Clicking Refresh while Details is open returns to the normal chooser, removes Details and reports Locations loaded, in the same-sized sheet.
- Final workspace remains Ready to scan. The API check also reported no saved global scan; no scan/removal action was invoked. The isolated app and helper are closed after acceptance. Other running apps were left untouched.

[Structured evidence](native-storage-details-pane.json) records package hashes, catalogue observations and exact scroll values. Component examples: [short issue](native-storage-pane-shortcut-light.png), [limit-only](native-storage-pane-limit-light.png), [long error](native-storage-pane-error-dark.png). The [offscreen scrolled capture](native-storage-pane-long-dark.png) retains the documented missing-heading limitation and is not presented as the live result.

This closes the scoped Details placement, long-list live scrolling and Escape-routing gate. It does not establish real provider/offline/disconnection behavior, chooser-to-file-panel acceptance, physical frame pacing or whole-app rendering correctness.

## Preservation and cleanup

All 107 prior comparison apps /535 recorded hashes and the owned fixture file remain unchanged. Prepared381 and its isolated copy pass strict deep signature verification. Normal installed targets were not replaced. The seven temporary shortcut links were removed by recorded inode/target match; only six explicitly created empty provider directories were removed, with the real target preserved.

After all test/build/app/helper owners exited, three exact owned build/cache/render directories passed ownership, identity and no-open-file checks and were removed: **13,040 files /1,387,831,296 allocated bytes**. Final381 package hashes and strict signature still match. This is removed artifact allocation, not net APFS free-space growth. The prepared/QA apps, fixture and selected small render evidence are retained. No worktrees were created.
