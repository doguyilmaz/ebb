# Native first-scan file review and restore

The release walkthrough starts with a fresh app and helper profile. Its default scan is a generated folder with three files. Project Archive and Media Library each contain a file named **Summer archive - camera masters and final exports.mov** with different contents and sizes. The signed 824, 825 and 826 apps completed the walkthrough in light and dark at 1380 × 900 points on macOS 26.7.1. The test starts the configured folder from the welcome page and verifies the presented paths and independent filesystem fingerprints with the packaged helper.

1. Start the first scan, open Project Archive from Storage’s largest items, switch to Browse List and include one file. Only the Project Archive file appears in the unapproved review. Confirm is disabled, the source files still match, and no operation exists.
2. Acknowledge the review and move the item to the isolated Trash. The helper records one successful action and keeps the original inode and bytes in the fixture Trash. The other two paths, including the same-named file, are unchanged.
3. Open Removed files from the result and select Put back while the original path is occupied by a new fixture file. The UI reports the conflict. Both files remain intact and the history gains no Undo. Clear the test conflict and retry. The original inode and bytes return. **This cleanup** shows one restored row. **Back to Browse** opens the previous folder and mode, with the file visible.
4. Quit and reopen the same isolated profile. Full Removed files history retains separate Trash and Put back receipts for that exact path. Both app-owned helpers exit on quit. The main window retains its geometry at every sampled workspace stage. Review and result have equal modal bounds.

Separate runs on all three builds replaced the reviewed target in the owned fixture before confirmation and kept its previous version at a different path. The result showed **Cleanup needs attention**, **Kept** and **changed since the plan was made**. Both versions and the same-named neighbor were unchanged after refusal. The receipt recorded refusal with no Trash path.

The baseline passed 1,249 XCTest cases with eight conditional skips and no failures, plus 377 Swift Testing cases. All 30 Go test packages and the four race suites for cleanup, app, server and scanner passed.

## Review Details focus

Opening the sheet on 824 gave the first **Details** button a blue focus effect plus ebb’s outline. Build 825 gated ebb’s outline on the review window’s keyboard input. The blue borderless-button effect still appeared at opening. Build **0.8.580 / 826** uses the shared native ebb surface style on the Details action, retains the same focus binding, and renders its indicator when the review window receives keyboard input. Its horizontal padding leaves the row height available to the existing layout.

In signed 826, a pointer click opened the review without a colored box around Details. The button retained keyboard focus. Space opened the exact row’s details. Escape returned focus to the same control and the ebb outline appeared. Discard cleared the draft and kept every fixture file. The fixed comparison crop records the blue effect on 824 and 825 and the 826 opening and keyboard states. The candidate passed 45 focused XCTest cases and one Swift Testing case. Its seven packaged-helper checks include descriptor-bound selection, stale-location refusal, exact duplicates and mixed-review discard.

The full walkthrough scans the configured default local folder. The native file-panel selection attempt did not verify the intended folder, so that attempt was stopped before starting a scan. Spoken VoiceOver, earlier macOS releases, full display pacing, real cloud folders and physical external media retain separate acceptance checks.

[Walkthrough and focus comparison](../../dist/native/Comparisons/824-826/review-and-restore.html) · [Recorded checks](../../dist/native/Comparisons/824-826/checks.json) · [Finder comparison](<../../dist/Compare Apps/05 Önce ve sonra/824-826>)
