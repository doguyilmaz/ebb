# Native Apps / quick actions QA — 0.5.0 / 213

Isolated `ebb Refined QA.app`, its own generated home and loopback port. The user's running Preview and installed engine were left alone. No real files were removed. The current comparison package is `dist/native-refined/ebb Refined.app`; previous 0.4.1 / 210 and 0.4.0 / 206 packages remain separately preserved.

## Observed UI

- Active-window dark and light appearances at 1200 × 792 points. The long app title fits two lines without moving the file-list header relative to the short title.
- Native app list uses a quiet rounded selection and overlay scroller; the original SwiftUI List's thick reserved scrollbar was reproduced and replaced.
- App detail shows a native outline with category/individual checkbox selection, sizes and readable parent locations. Full locations remain in tooltips and Copy location / Show in Finder context actions.
- Fixture includes 201 additional preference files, a long multilingual filename and shared group-container data. The shared data remains disabled/kept. A separate native data-source test verifies all 2,000 file entries remain accessible, and a selection refresh does not reopen a deliberately collapsed group.
- Reset app opens a 204-item data-only review. The app bundle is excluded, all exact file paths remain in the review, the action explicitly says Move to Trash, and approval is initially unchecked. Go back retains the data-only selection. No removal was executed in this visual pass.
- Quick actions opens a native menu. Its toolbar trigger now shows its text and reports “Quick actions” to accessibility instead of the SF Symbol's “Flash” name.
- Menu bar preference toggled off/on in the isolated app; the setting reflected each state. Native status-menu pointer/keyboard traversal was not exposed by this automation surface, so it is not claimed verified. Menu enablement and weak store ownership have focused tests.
- Closing and reopening the workspace through Launch Services restored the window. Quitting stopped the QA app; Preview remained running.
- 50 page changes across Storage/Browse/Clean up/Duplicates/Apps completed. These checks establish navigation/lifecycle behavior, not display frame rate.

## Validation

73 release Swift tests passed. Signed 0.5.0 / 213 package built with the macOS 12 deployment target. Execution on macOS 12 itself remains unverified. No engine source changed in this wave. The expanded native integration smoke also passed against the packaged helper: selected app data moved to Trash, the bundle and other locations stayed present, and undo restored the exact original contents. The smoke runner now builds release products and removes its temporary helper/home/log together, avoiding a separate debug cache and leftover binary.

## Memory follow-up

RSS: 183.5 MiB after warming the UI, 170.4 MiB after 25 page changes, 170.6 MiB after 50. [Raw samples](native-apps-memory-213.json). This short sequence did not show continuing RSS growth; it cannot establish a leak-free lifetime.

`leaks` on the ad-hoc release process reported that the process is not debuggable and only readonly memory contents were available. It reported 4,758 blocks / 248,064 bytes, including SwiftUI tag/binding cycles around the Findings safety picker, accessibility arrays/actions and system XPC connections. These restricted results need attribution with a debuggable, instrumented QA-only package and a before/after workload. They are neither dismissed as framework noise nor reported as a confirmed product leak. The release/comparison package is not given debugger entitlements.

The subsequent [instrumented comparison](native-picker-memory.md) isolated and removed the picker tag/binding cycle in 0.5.1 / 214. Broader system/accessibility reports are described separately; no blanket leak-free claim is made.
