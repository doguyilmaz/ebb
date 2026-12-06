# Design polish

Prepared **0.8.187 /433** from `f3687ab`. It covers the 69 commits after `c7aa25b` (checkpoint 432).

## What changed

**Web UI**
- Explore, Sources, Overview age buckets and quick cleanups load before the page shows, so charts and labels no longer pop in.
- History timeline keeps at least a minimum span so tick labels do not repeat. Zero-byte age rows get a baseline tick and a muted label.
- Treemap collapses single-child and dominant folder chains into one header. Sunburst hover is softer, tips stay off the centre disc and the disk name shows at the root.
- Secondary columns hide in list and package tables on narrow screens. Segmented controls stay on one line and the active mobile nav item scrolls into view.
- History uses styled selects. Findings, Explore and Cleanup share one Check component.
- Buttons, inputs and selects follow one height scale with centred text.
- Empty and error states use structured cards. Missing glossary tooltips were added.
- The Sources flow chart fits phone width. List rows keep even spacing, page toolbars wrap instead of clipping and History From and To line up on phones.

**Native motion**
- Workspace transitions and disclosures use one motion curve. Launch, navigation and sub-views fade instead of cutting, and the command palette fades in and out.
- A section switch waits for its first data and shows a loading indicator only after a delay. Overview and Settings load their data before display.
- Interactive surfaces have hover, press and focus feedback. Popovers open without a focus ring on the first button.
- The location bar shows once ebb is connected. The Browse title stays still and folder rows fade when drilling in.

**Native visual fixes**
- Space flows ribbons stay clear of labels. Quick Actions fits inside the window. Its popover opens again when the toolbar button sits near the window edge.
- Empty Reviews and Clear controls are hidden and the active saved review is a pill. Large file from shows GB without changing the saved value.
- Dates and columns are unified in Apps and Removed files. Clean up and Left behind have clearer empty actions. Duplicates compare keeps the third copy visible and the pane titles level.
- Tooltips explain Keep, Extra, Library data, the Sources tabs, age, on-disk size, safety and workers.

**Palette and rail**
- Surfaces use neutral system colours and one tide accent, checked for contrast in both appearances. Blue and violet accents were replaced in Browse, Quick Actions, Apps, Settings, maintenance icons and used-space bars. AppKit segmented controls and checkboxes take the tide tint.
- The rail sits on the sidebar material with a smaller logo and even icons. Labels stay in primary ink and the focus outline appears only when focus leaves the selected page.
- Pages are listed in rail order with the same names in the rail, menu and palette. Explorer is Browse and helpers are Background helpers everywhere. ⌘7 to ⌘9 open Homebrew, History and Removed files.

**Alignment**
- Search field text, toolbar pickers, table and caption baselines, section insets, icon widths, spinner indents and sibling control heights were aligned across the native panes and sheets.

**Other**
- DerivedData for a project behind a link to an unmounted volume is no longer reported as orphaned.
- The scan completion storm tests fail instead of hanging. Four test fixes cover offline preferences, the removed apps header overlap check, Duplicates loading and the Duplicates compare layout.

## Measurements

| Item | Value |
| --- | --- |
| Light accent `#0d786a` with white text | 5.4:1 |
| Dark accent text `#52bba2` on the window | 5.8:1 |
| Dark accent fills `#1b7e6d` with white text | 5.0:1 |
| Native alignment flags | 510 → 154 |
| Web alignment issues | 110 distinct → 0 real, 9 intentional exceptions |
| Requests after a scan ends | 27 → 9 |

The remaining 154 native flags were classified as intentional or detector noise. The web figures come from the detector runs in the implementing commits. None were measured again on the 433 package.

## Validation

`make check` passed: go vet, all 30 Go packages with tests, gofmt, the UI typecheck, 90 bun tests and `swift test` (828 XCTest cases with 7 skipped, 253 Swift Testing tests). The app, fsevents, server, daemon and detect suites passed with the race detector. All 20 `make e2e` scenarios passed.

The package signature passed a strict deep check. The bundle reports 0.8.187 build 433 and its helper reports 0.8.187. Removing the build scratch released about 338 MB.

Screenshots of the packaged build came from a copy with its own bundle id, sandbox mode, an isolated home holding two saved scans and its own port. They cover Storage, Browse, Clean up, Duplicates, Apps, Insights, History, Settings, Homebrew, Removed files, Quick Actions, the command palette and the rail in Main and More, in light and dark. The web pages were captured in light and dark at 1440 and 390 px wide. The images are not committed.

The first launch of the copy through the automation tool ignored the sandbox variables and connected to the default port for about 10 s before it was quit. The copy was relaunched with the variables set and connected only to its own port.

## Open

The wording of Check for changes and checks across different volumes wait for product decisions. A check for changes on a different volume still reads the whole tree. App launch time and frame pacing remain unmeasured.
