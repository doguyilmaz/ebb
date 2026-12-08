# First-use journey in the native window · 0.8.694 (940)

Package 940 ran as its own process against a sample home with its own helper and port. `lsof` showed connections to that port only. Controls were driven through Accessibility while the app stayed in the background, so pointer travel, keyboard input, focus rings and spoken output are outside this pass. Window captures omit the sheet shadow.

## Journey

| Step | Result |
| --- | --- |
| Open | The start page names the scan location and states that scanning never removes files. |
| Find why the disk is full | The 133 MB sample scan completes within a few seconds. Storage lists the largest folders with their share, the estimated cleanup total and the number of suggestions. |
| Inspect a folder | A largest-item row opens Browse at that folder with the breadcrumb, size and file count. |
| Review an item | Checking a folder enables Review selection. The review names the action, states that permanent deletion cannot be restored and offers Discard review, Review later and the confirming action. Details shows the full location and a Back to items control. |
| Return | Review later returns to the same folder with the checkbox still set and a Resume review control. Storage shows the selected item in place of the estimate. |
| Relaunch | The saved review remains in the status bar and reopens the same plan. The Browse checkbox is cleared. |
| Rescan | During the update the page states that it shows the saved scan, the scan control becomes Stop and the review actions are unavailable. The layout is the same in the captures taken during and after the scan. |

Sizes and appearances covered: dark at 1380 × 900 for the whole journey, dark at the 1200 × 792 minimum for Storage and Settings, light at 1380 × 900 for Storage, Browse and saved reviews, light at the minimum for the review, Clean up, Apps and Duplicates. Insights, Homebrew, History, Removed files, System activity, Maintenance and Background helpers were captured once each at the minimum size in light.

## Findings

| Surface | Observation |
| --- | --- |
| History | At the minimum width the last time label on the chart axis is cut to one character. |
| Dates | Two formatting paths are in use. With the region set to Türkiye and the language to English, Apps shows `Dec 5, 2026 at 18:54` while Storage shows `5 Dec 2026 at 18:49:50`. |
| Saved reviews | The review title is shortened in the middle on one line. The full title is available only as a tooltip. |
| Review in dark | The sheet body and the dimmed window behind it have nearly the same tone in the capture. Check the edge by eye in the foreground. |
| Duplicates | The minimum-size choices read `1 MiB`, `10 MB` and `100 MB`. |
| Background helpers | The sample workspace has no helpers. The empty state suggests trying another name or filter. |

None of these is fixed in 940.

## 0.8.695 (941)

Package 941 was checked the same way on a fresh sample home after the full suite passed: 1,408 XCTest cases with 9 skipped and 404 Swift Testing cases.

| Surface | Change |
| --- | --- |
| Browse list | A row with no second line centres its name, file count and date on the icon. Size keeps its share below it. |
| Browse footer | The line above the review button reads Nothing selected in place of a blank. |
| Saved reviews | Checking and failure messages use the footer line. The blank row above the list is gone. |
| History | Axis labels stay inside the chart at the minimum width. |
| Dates | Date text uses one formatter. Chart axis labels still use the month-first form. |
| Removed files | The divider above the action area is hidden while nothing is selected. |

Still open: the saved review title, the review edge in dark, the Duplicates size units and the Background helpers empty state. In History, after a second scan arrived while the page was open, From showed the newer scan and To the older one. This was seen once and is not traced.

[Captures](../../dist/native/Comparisons/941-journey)

[Captures](../../dist/native/Comparisons/940-journey)

## 0.8.696 (942)

- History reproduced the reversed dates when a second scan arrived. The new tests check the comparison request uses the first scan as From and the second as To, and that a manually reversed pair survives refresh.
- Saved review titles wrap to two lines. A macOS layout test checks that the second line fits within the 92-point viewport for one review.
- Homebrew reports when inventory has yet to be read. Background helpers distinguishes an empty inventory from a filtered list. The General settings subtitle names the controls on that page.
- The Duplicates thresholds are 1,048,576, 10,000,000 and 100,000,000 bytes. The existing labels accurately express those thresholds.
- A screen capture of the inactive SwiftUI test window shows a thin border and shadow around the dark review sheet. A second pass opened the review in the active 942 app after scanning an isolated sample home. The heading, contents and footer were visible. The thin outline was indistinct in the 1× window capture, which excludes the shadow. [Test window](images/review-sheet-edge-942-dark.png) · [Active 942 window](images/review-sheet-edge-942-active-dark.png)

The packaged helper passed all seven bound-scan checks against a disposable sample home, including duplicate search, a rescan and preserving the selected files byte for byte after discarding their review. The web UI passed 92 tests, and the Go walk, app and history packages passed 544 tests.

The 942 helper also scanned a disposable local directory containing 48,012 files, of which 48,000 were empty and 12 were 1 MiB. The first run took 92.9 ms including launch and save. Five warm runs took 82.4–86.0 ms, with a median of 84.3 ms. All six runs counted the same files. Timing covers this directory on local APFS and leaves intermittent delays on other workloads unmeasured.

The 942 helper also passed the ownership handoff checks, including refusal while a review is pending and a successful scan after replacement. On a disposable APFS image, the helper rejected stale approval after a different volume returned at the same mount path. The incremental scan age check matched a full scan across all three fixture directories.

The packaged helper preserved the previous scan metadata and tree across Stop and forced helper exit during a full walk of 30,000 sample folders. After reopening, a retry reflected the fixture edits and matched the saved tree from an uninterrupted reference scan. The existing Stop benchmark settled in a median of 13.8 ms after the request on this warm local fixture. The packaged native client integration suite passed, including Trash and exact-byte undo, pending reviews, helper ownership, and the live event stream. The mounted workspace and store checks passed 13 XCTest and 23 Swift Testing cases. A separate live macOS check used a desktop build from the 942 source with a temporary launch configuration for the sample home, a separate preferences identifier and the packaged 942 helper. The Stop button showed “Scan stopped · previous results kept.” The original metadata and tree kept the same file identities, timestamps and SHA-256 hashes through Quit and reopening. The next full scan found 160,010 files, including 160,000 added fixture files, with no read problems. After quitting and reopening again, the UI showed the new count and the two saved files matched byte for byte.

The full native run passed after fixing the scan-event fixture’s wait for the main actor under parallel rendering load. XCTest ran 1,411 cases with 9 skipped and zero failures. All 405 Swift Testing cases passed, including the three scan-event tests.

## 0.8.698 (944)

The startup and navigation probes used an isolated copy of the Apple Silicon candidate with a temporary bundle identifier and an ad hoc signature. Each launch started a new app and helper with a synthetic saved scan of 28 files. The Apple Silicon Mac ran macOS 26.7.1 with warm filesystem caches. One warmup preceded two measured launches.

| Milestone | Result |
| --- | ---: |
| Window visible from process start | 216–240 ms |
| Workspace ready in process | 310–317 ms |
| Folder map published in process | 448–467 ms |
| Browse Rings after an Accessibility press began | 146–147 ms |
| Duplicates broad and reference search to final changed frame | 151–174 ms |

The Browse press itself took 79–84 ms and is included in its timings. The Duplicates timings include the helper and result event. In four foreground switches using four sample photos, the settled comparison included Keep and Load preview. The earlier missing-controls observation did not recur. One occluded Browse attempt and one Duplicates attempt that lost foreground were excluded.

### First use, keyboard and restore

Two more runs started from empty app state and empty scan history. Each staged the 944 app with a temporary bundle identifier and an ad hoc app signature, kept the packaged helper unchanged, and used a separate sandbox home and port. The probe requested a nonactivating launch on macOS 26.7.1.

- **First scan and Browse.** The welcome page showed Start scan before any result existed. Pressing it saved a full scan rooted at the sandbox home and opened the workspace. Browse showed the generated files. The total in scan metadata also included the helper’s sandbox state files.
- **Review and discard.** Checking one fixture file opened a review for its exact path. Synthetic Space and Escape events posted to the desktop process opened and closed Details, and Accessibility reported focus back on that file’s Details button. Discard returned to Browse. All three fixtures kept their SHA-256 and modification times.
- **Trash and restore.** A separate run confirmed the same single-file review and moved the file to the sandbox’s `.Trash`. After Open Removed files and Put back, the file returned to its original path with the same bytes and no remaining Trash copy. All three fixtures again kept their SHA-256 and modification times.

### Download quarantine and permission checks

The notarized DMG was mounted read-only, and its app was copied to a temporary Applications directory. With the download quarantine attribute set on that copy, an uncached Gatekeeper assessment accepted it as Notarized Developer ID. Gatekeeper accepted the DMG and its stapled ticket validated. Both copied executables were arm64 with a macOS 12.0 deployment target. The bundle was never opened during this assessment.

The Swift permission guidance test passed for app, terminal and standalone command owners, and 46 Go tests passed across the volume and system packages, including the access probe and app-owner detection. These tests use fixtures. A graphical first launch from the DMG on a clean account, real Full Disk Access prompts, physical keyboard and spoken VoiceOver remain open. Performance coverage still needs cold filesystem caches, larger Browse and PDF comparisons, and repeated-use resource checks.
