# Settings workspace redesign

Source checkpoints `c4559b9` and `c65e6f5`, following `0.8.56 /302`; no feature is removed. This is an intermediate Settings improvement, not completion of the broader redesign.

| Before | After / verification target | Why |
| --- | --- | --- |
| A long form mixes immediate app preferences with saved engine rules | Four directly accessible categories: General, Scanning, Protection, Connections | Make destinations understandable without a second sidebar or nested disclosure hunt |
| Appearance is a small selector separated from a distant switch | Three compact appearance previews and menu-bar behavior in one section | Keep visual choices together and distinguish them from scanner configuration |
| Fixed 215-point labels leave long vacant rows | Readable adaptive sections with their controls next to the relevant explanation | Use width for related information without making text tiny |
| Settings above the fold hides protection and scan behavior | All categories visible in the fixed navigation bar | Preserve advanced controls while improving their discovery |
| Failed save is only reported through global store error | Persistent local save result with bounded details; draft survives | Settings also runs in its own native window |
| No way to abandon a multi-field draft | Discard changes restores the last accepted engine settings | Undo only unsaved edits, with no filesystem or settings write |
| A hidden section could retire its service monitor | Once visited, Connections stays mounted and inactive behind other categories | Changing settings categories must not cancel an admitted service operation |
| Search Cancel can clear text without an active editor notification | Wire native control target/action as well as text-change delegate; deduplicate publication | Live QA reproduced the stale filter when the search field was not focused |
| Similar scanning panels had different heights | Paired panels share the intrinsic height of their row; headings and internal sections align | The user's size-consistency feedback is an acceptance requirement, not optional polish |
| General sections had different divider positions and a disconnected service link | Shared section geometry and an explicit service-navigation affordance | Make related controls read as one composed screen |
| Different category width limits left an unexplained right-hand gap | A single content-width limit with matching page insets | Keep the page, controls and footer on a coherent alignment system |
| Live QA found the retained Connections scroll subtree remained in the accessibility tree | Hide the specific native scroll view and its accessibility subtree while retaining its SwiftUI owner | Hidden destinations must not leave invisible controls for assistive navigation |
| SwiftUI's protection editor displayed a full-height inactive scroller | An owned native plain-text editor with a small auto-hiding overlay scroller | Keep scrolling native and quiet; prevent quote/dash substitution from changing literal rules |

## Retained capability map

General retains System/Light/Dark appearance, menu-bar access and the low-space threshold (including 0/off). Scanning retains default root, folder chooser, worker count 0/automatic through 64, stale-day threshold, large-file threshold and background scan changes. Protection retains editable newline-separated patterns, a folder chooser and all five common-folder suggestions. Connections retains the existing service review/recovery/log workflow, ignored findings, web origins and mounted disks. Full Disk Access and engine/sample-workspace information remain reachable in the header. Scanner settings still require an explicit Save; appearance/menu-bar choices remain immediate. Nothing changes removal authority or a real user's files.

## Evidence to collect

Native cancel action without a field editor, stale/disabled search callbacks and binding teardown; complete draft discard/protection behavior; every category at both 1112×704 and 720×740 in light/dark; native category switching with draft and service-monitor retention; visible save states; live foreground/unfocused search clearing; exact-source package/signature and preservation checks. Do not call this screen complete from a render count alone.

## Automated verification

The final full native suite passed at `c65e6f5`: 504 XCTest cases discovered, 502 passed and two optional tests skipped; all 234 Swift Testing cases passed (736 passes total, zero failures). The two skips require the optional authored signed universal fixture and owned-helper removed-app integration scenario; they are not claimed as tested in this run. Before that full run, all 13 final Settings/editor/search focused tests passed. The earlier 734-pass full run and 11-test presentation recheck preceded the live-discovered corrections below.

The focused checks exercise native unfocused cancel, duplicate callback suppression, disabled/foreign/retired callbacks, binding-owner release, complete draft discard, exact protection-rule removal, native category changes, retained service-reader ownership, transport failure, accepted server normalization, changed connections and duplicate-save suppression. Native render checks cover all four categories at 1112×704 and 720×740 in light/dark, plus dirty/saving/failed/saved/offline feedback. All base fixtures fit their viewport; paired panel top and bottom edges match within one rendered point. This is not a claim of zero leaks across the app, measured FPS, every localization, or complete reference-app parity.

Retained renders: [Scanning, narrow/light](images/redesign310-preferences-scanning-720-light.png), [Scanning, wide/dark](images/redesign310-preferences-scanning-1112-dark.png), [General, wide/light](images/redesign310-preferences-general-1112-light.png), [Save failure, narrow/dark](images/redesign310-preferences-feedback-failed-720-dark.png).

## Live candidate findings and correction

Candidate `0.8.57 /303` verified the native unfocused search cancel: leaving Apps for Settings and returning, then clearing without focusing the editor, immediately restored all 12 fixture apps. Switching List to Icons retained the cleared filter. The original List/filter preferences were restored. An unsaved stale-day edit (30 → 31) survived category navigation; Discard restored 30 without a settings write. General/Scanning/Protection/Connections and light/dark presentation were inspected. The initial Storage view fit without an outer scroller.

Live QA also caught two issues that the first layout fixtures did not cover: the hidden Connections subtree was still exposed through AppKit accessibility, and the raw-pattern editor showed a full-height inactive scroller. These are corrected after `c4559b9`, with native subtree visibility/lifetime assertions added to category navigation and native editor tests for exact Unicode/quote/dash input, empty/overflow scrolling, disabled/retired callbacks and binding release. All 13 focused tests passed. Candidate 303 is preserved for comparison, not presented as the final corrected build. The advanced-editor click produced one transient `AXError.failure`; a fresh accessibility/screenshot observation confirmed the editor had opened, with no repeated click.

The corrected candidate `0.8.58 /304` was packaged from `c65e6f5` and checked live in the isolated QA app. The empty editor no longer shows a scroller. Native paste preserved `~/Müşteri arşivi/東京/**` and `/owned/a--b/"quotes"/**`; switching to folder rows preserved both, and Discard restored the empty original draft without saving. CUA keyboard simulation initially dropped some Unicode characters; direct native `insertText` tests and native paste preserved them, so this is not reported as an application input defect. Hidden service/web/disk buttons are absent from the live accessibility dump and return on revisiting Connections. The raw dump still includes an empty retained scroll wrapper; native `isHidden` and `accessibilityHidden` are separately asserted, and a complete VoiceOver journey is not claimed.

QA was quit and observed absent. Preview remained open. No cleanup, settings Save, service mutation or Homebrew update was performed. Strict signatures and fingerprints were verified for candidates 302/303/304 and the unchanged normal target; the fixture installer hash also remained unchanged. The normal target stays at `0.8.31 /277`; it was not restarted. The private QA uses its existing isolated runtime, so live presentation checks are not a separate full integration test of every packaged-helper operation. [Machine-readable package and test evidence](native-settings-workspace.json).

## Visual acceptance and remaining direction

The initial unequal panels were a real presentation defect. An initial measurement also incorrectly compared OCR glyph bounds (different ascenders/descenders) and assumed a color profile; it was replaced with direct rendered surface-edge measurement. The resulting check verifies both panel tops and bottoms in both window sizes and themes, rather than relaxing the requirement.

These Settings changes establish a usable intermediate screen, not an approved final brand direction. The latest user feedback calls for a stronger redesign across the whole product. The next composition pass should reduce the repeated card-dashboard feel: a recognizable disk visualization as the main workspace anchor, a quieter connected information region, and a deliberate action hierarchy. The primary navigation and every feature remain. Do not inflate wrappers or introduce decorative widgets simply to fill a window; do not substitute rounded rectangles, accent colors or more animation for task clarity and visual quality. Verify full-window compositions, not isolated controls alone.

Finished owned build/render directories were identity-checked and removed (1,112,190,976 allocated bytes); four representative renders and every prepared comparison app remain.
