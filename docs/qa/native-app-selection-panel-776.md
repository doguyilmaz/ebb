# See what an app-file selection includes

Build **0.8.530 /776** replaces the Apps file selection menu with a native popover. Each available choice says what it includes and shows the number of items it will check. The current matching choice has a checkmark, and the footer shows the total currently checked. The popover states that a choice replaces the entire draft, including checks hidden by a filter. The existing **Show … hidden** link remains the way to inspect those paths without changing them.

The five choices and **Deselect all** use the existing inventory path sets. App and data still excludes helpers, browser registrations and uncertain relationships from the bulk scope. Recent-document history remains explicit. When only individually selectable files are available, the popover points to the list and still allows clearing the draft. The maintenance action remains a separate review.

To compare builds **775** and **776**, open **Apps → Library**, select an app with checked related files, and open **Select…**. The [appearance and scope gallery](../../dist/native/Comparisons/775-776/apps.html) contains the rendered full and individual-only states in both appearances. Use the [comparison catalog](native-comparison-catalog.md) to open either prepared app.

## Verification

The regression fixture checks exact paths for every choice against an installed app, routine preferences and caches, shared data, a helper, a browser registration, and personal history. It also covers a missing app and a catalogue with only deliberately selectable relationships.

Mounted verification checks every title and explanation, footer and row spacing in both appearances. The initial captures found three unnecessarily wrapped explanations. Shorter copy fits the five choices with aligned rows. The existing file filter regression checks the same AppKit outline viewport across all, selected, kept, matching and empty states at 610 and 781 points.

The foreground replay of the signed 776 app selected **Caches only**, reopened the popover and read its checked state, then dismissed it with Escape. Opening the popover and choosing a preset preserved the exact file outline frame. Choosing the preset created no pending review. **Review app data…** opened a single-item review containing exactly the fixture cache path. Discard preserved the one checked item and emptied the review queue. **Deselect all** cleared the draft. All six fixture fingerprints matched after exit, and both the app and its helper stopped.

The focused run passed 55 XCTest cases. The serial Swift Testing run passed 366 tests across 65 suites. Both prepared apps passed strict deep signature verification. Seventeen packaged helper checks passed, including exact related-file review and byte-for-byte Trash/Undo in an isolated fixture. The foreground interaction covers one local app and does not measure physical frame pacing or verify spoken VoiceOver.
