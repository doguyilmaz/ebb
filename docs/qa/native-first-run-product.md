# Ebb’s first scan and product promise

November 24, 2026. **See where space goes. Decide what stays.** The first-run window uses an enlarged drawing of the original ebb mark. It shows the location before Start scan and explains that scanning leaves files in place. The location chooser opens the existing disk and folder selector. Start, walk, analysis and stop feedback stay beside the same action.

| Before | After | Why |
| --- | --- | --- |
| Centered app icon and two similarly weighted buttons | Spectrum brand mark beside a left-aligned heading, named scan location and one primary action | The first task reads in order and the app has a recognizable silhouette. |
| A generic scan-time claim on the landing page | Scan a location, explore its contents, review the exact files | The promise holds for different disks and filesystems. |
| The example amount labelled as space that could go | The amount is labelled as listed for review | An estimate is a starting point for review. |

[Light at 1200 × 740 points](images/ebb-first-run/idle-light.png) and [dark at 1200 × 740 points](images/ebb-first-run/idle-dark.png).

Fifteen focused Swift tests passed. The mounted first-scan test checks both appearances at the minimum window size. Headline and action anchors hold across scan phases. The footer and divider stay in place, and the saved dashboard appears after the first scan.

The signed 438 app opened in an isolated fixture. The location chooser could be opened and canceled, the displayed fixture location was scanned, and Storage opened with the saved result. Review files led to Cleanup, where a single item’s exact path and operation were listed. Review later saved the pending review. No action was executed.

## Review and storage follow-up

Build 439 labels the containing disk’s capacity and the selected scan location separately. The cleanup confirmation names the selected operation. Trash, permanent deletion, emptying Trash and tool-managed cleanup each state their recovery behavior. Mixed reviews identify the limits of Undo. Return is assigned only for local Trash-only reviews. The site’s share artwork uses the same promise and spectrum mark as the app.

| Before | After | Why |
| --- | --- | --- |
| A folder name beside an unqualified available-space number | Scan location and Disk capacity are explicitly identified | A folder scan and its containing disk report different totals. |
| Remove selected files on a permanent action | Permanently delete 1 item with a visible recovery warning | The consequence is clear at the button. |
| Return assigned on every confirmation | Return assigned for local Trash-only reviews | Permanent, tool-managed and external approval actions require deliberate activation. |

Sixty-three focused checks passed, including stable footer positions for each action in both appearances. Live 439 opened a saved folder scan, started a permanent cleanup review and then opened a recoverable installer review. The installer’s button was disabled with its acknowledgment unchecked. Both reviews were left unapplied. The exact packaged helper passed the separate owned smoke suite with byte-for-byte Undo.

The full Swift run finished with 834 XCTest cases, seven skips, zero failures and 254 passing Swift Testing cases. Headless Chromium checked the local landing page at 360, 768, 1024 and 1280 pixels for heading, Mac download and web window links, viewport fit and artwork placement. The page and share artwork are repository changes.

The first-run changes and review effects are verified in this scope. Continue the Storage-to-Cleanup journey through the visual hierarchy of the first result, explicit provenance and readable group/item details. Apply the same standards in Apps and Duplicates. The product-wide design, physical frame pacing and broader accessibility remain open.

## First scan scope and brand

Build **0.8.200 /446** brings the spectrum rings and the two results of scanning into the same opening view. The location row shows a chosen folder’s full path when it fits and preserves the full path in its help. The first scan keeps its verified folder identity after a stop. The toolbar, application menu, menu bar and command palette use the same full-scan command. Unverified or unavailable folders require another selection.

| Before | After | What this changes |
| --- | --- | --- |
| The brand mark sat next to a generic description. | The mark sits above a short guide to the Storage result and file review. At the minimum window size the scan controls and both guide rows fit without an outer scroller. | The first action and what follows it can be read together. |
| A stopped first folder scan returned the opening view to the engine default. | The first scan retains the selected location and verified identity for retry. | The person can retry the folder they chose. |
| A separate illustrated disk bar led the public product page. | The page shows the rendered native Storage workspace with clearly identified studio sample data. | People can see the interface they will use before downloading. |

The mounted workspace test covers light and dark appearances at 1200 × 740 points. It checks unchanged headline, action and footer anchors during scan, analysis and stop. Command tests check the same folder and identity on retry and require explicit reselection after failed verification or lost location. The full Swift package ran 849 XCTest cases with seven opt-in skips and 265 Swift Testing cases, with zero failures.

Argent opened and canceled the picker in an isolated macOS QA copy. The displayed Studio Review folder scanned, the saved result appeared, and Review files opened Cleanup. The same 15-step replay passed twice from fresh fixture state. All 20 original file hashes remained unchanged. The QA copy used the current Swift executable and the helper from build 445. The signed 446 package’s exact helper passed the native integration smoke, including isolated Trash and byte-for-byte undo. The local product page loaded its first native preview and fit Chrome widths of 360, 768, 1024 and 1440 pixels. [Native Storage sample](../../site/public/img/storage-native.webp).

The first Cleanup visit may display a permanent-delete consequence for the automatically inspected category while there is still no selected file. This needs a clear first decision and explicit review context. The redesign, design acceptance and physical frame pacing remain open. [Product direction](../NATIVE-REDESIGN.md#product-direction).

## First visit to Cleanup

Build **0.8.201 /447** starts with an unselected outline and a summary of the current view. The summary counts reviewable findings, guidance and any ignored items shown. Opening a row inspects it. Its checkbox separately includes eligible items in the review. An explicit category link from Storage still opens that category. Cleanup summary in the inspector returns to the summary and keeps the checked items.

Mounted light and dark tests started with a permanent-delete category as the largest result. The first view had zero selected rows or checked items. Selecting the row showed the consequence and the individual review control. Returning to the summary preserved checked items and the outline viewport frame. Filtered, empty, retained and failed cases ran in the same focused suite.

The live route from Storage opened the summary. Inspecting Old projects revealed Delete permanently with zero items checked. Checking the item, returning to the summary and opening the bulk review showed the exact `node_modules` path and consequence. Discarding the review returned to the same checked item. The 28-step flow passed twice and the 20 files in the isolated Studio Review fixture matched their original hashes. The QA copy paired the current Swift executable with the 446 helper. The exact signed 447 helper passed the separate integration smoke test.

The full Swift suite ran 849 XCTest cases with seven opt-in skips and 266 Swift Testing cases. Both suites passed. Build 446's bundle and executable hashes remained the same.

## Original mark and example

The 447 artwork put a 247-point ring in a 226-point clipped region. The fixed dark surface dominated the light workspace. Build **0.8.205 /451** uses the same full, colored ebb artwork as the earlier opening screen. The figure has a square drawing area with clear space around the artwork. The adjacent folder names, sizes and bars form their own labelled example. The surface uses the Storage workspace appearance and follows light and dark modes.

The native title bar showed an almost white Scan label against the light toolbar while the control remained actionable. The toolbar now uses native bordered button ink for Scan and Stop and uses the warning accent on the Stop symbol. The main scan action remains the primary control in the body. The final source passed six XCTest and eleven Swift Testing cases covering the first-run layout, Storage layout and bound scan commands. The side-by-side comparison uses the same sample location at 1200 × 740 points.

An isolated app with the final Swift executable opened in both appearances. The light window was inactive during capture and the dark window was active. The open window showed the full mark, the example, and the toolbar label in both captures. The exact 451 package passed strict signature verification and its helper passed the integration smoke. Build 447's comparison hashes matched.
