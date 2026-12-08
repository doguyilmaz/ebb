# Native scan-location chooser

November 16, 2026. Presentation source `fe44686`, following the bounded catalog `463c6da`. The complete cloud/external storage and whole-product design requirements remain open.

Prepared **0.8.95 /341** at `dist/native-refined/Prepared/0.8.95-341/ebb Refined.app`. Release build completed, both app/helper strict signatures passed, and all 67 previous comparison bundles /335 files retained exact file sets and hashes. [Package record](native-build-341.json). QA remains 339 because live native capture is unavailable.

After all owned test/build sessions terminated, process/open-file checks and root identity verification allowed removal of `/private/tmp/ebb-storage-picker-build` (10,872 files; 1,182,035,968 allocated bytes). Package, retained renders and logs remain; no other build tree or comparison app was removed.

## Behavior

The toolbar, first-scan location action and Spotlight's location command now open one native SwiftUI selection panel. Connected disks and cloud-folder candidates are grouped on the left; the selected location, path, availability and short context remain on the right. The existing native folder chooser remains available for custom locations. Scan/chooser handoff waits for sheet dismissal, and app shutdown discards pending intake.

The 740 × 548 pt panel reserves its content and action regions. Refresh retains rows, detail and scroll position until the response arrives; it does not blank the current list. Unknown/placeholder candidates cannot be scanned directly. A source is reread before starting the existing read-only scan flow; changed folder observations and changed/disappeared mount records require a new selection. Reconnection, cancellation and dismissal retire pending reads/selections. The native folder chooser also checks that its original engine connection remains current before starting a scan.

Only a missing endpoint (404) falls back to the older service's disk list, with an explicit update message. Access/server failures remain visible. Discovery issues are available in a bounded Details popover; they do not append an expanding paragraph to the panel. No removal, cleanup or provider ownership authority is granted by this chooser.

## Verified

- Six state/route-handoff XCTest functions: recheck/replacement, unknown/placeholder refusal, 404-only compatibility, held old responses, dismissal invalidation, retained refresh and shutdown handoff.
- Two native AppKit-hosted layout functions: 12 light/dark state renders plus an 80-folder scroll-to-last-row check. Loading, empty, error, selected long name/path, checking and placeholder/offline states retain the panel and footer; the final row is reachable without moving the actions.
- Seven existing palette tests and 16 connection-command tests passed. **31 distinct focused functions** across the final validation runs, not a whole-package test claim.
- The long-name light render and dark placeholder render were visually inspected. Group labels were increased from small uppercase text to readable 12 pt titles, and the affected layout checks/renders were rerun successfully.

Evidence: `/tmp/ebb-storage-picker-final.log` (14 XCTest + 16 Swift Testing functions); `/tmp/ebb-storage-picker-layout-final.log` (two layout functions, including the additional last-row check). The first compile exposed a main-actor formatting mismatch; marking the presentation property's actor boundary fixed it before passing tests. Earlier diagnostic logs remain in `/tmp/ebb-storage-picker-tests.log` and `-tests-2.log`.

Retained renders: [light](native-storage-picker-light.png), [dark placeholder](native-storage-picker-dark.png).

## Limits and next steps

Native live capture still returns `Computer Use server error -10005: cgWindowNotFound`. The existing QA application remains unchanged; live sheet placement, mouse/keyboard/trackpad behavior, custom folder handoff and real helper scan completion are not established by mounted renders or source tests.

The pre-scan catalog reread is **not atomic scan-root binding**. The existing scanner still receives a path, and disk continuity here is mount metadata rather than a durable volume identity. Bind the intended root to the descriptor actually opened by the scanner and invalidate disconnect/replacement before declaring that requirement complete. Continue provider-specific placeholder/offline/sync-deletion tests, custom-location policy and complete optional provider coverage. Real provider latency and whole-app smoothness/resource/leak acceptance remain open. All seven parent workstreams stay in `NATIVE-REMAINING.md`.
