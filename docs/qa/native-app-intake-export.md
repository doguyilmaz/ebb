# Native app intake and inventory export

Date: 2026-11-14. Branch: `feat/native-workspace`. Candidate: `0.6.0` / `218`.

| Before | After | Why |
| --- | --- | --- |
| Apps could only be reached by searching the current list | Native chooser, single application drop and a Finder/Open With URL handler | Start with a familiar app, then review its known scanned files |
| Selection was lost when leaving Apps | Store-owned selection, filter and sort | Return to the same app without repeating a search |
| Programmatic selection could remain outside the visible rows | Native table scrolls the selected row into view | Chooser selection and the visible list agree |
| Inventory was only available on screen | Local JSON and spreadsheet CSV of the visible list | Share or inspect the result without an upload service |

## Checks

- Release Swift suite: **85 tests passed**, no compiler warnings in the final test log. Tests cover URL scope, unresolved intake/navigation, the actual `NSItemProvider` file-URL bridge, rejected multiple/text drops, offscreen native selection, exact JSON, CSV boundaries and atomic local output.
- Native GUI on the isolated `0.6.0` / `216` bundle: chose Atlas Notes; saved all nine apps to JSON; filtered to Atlas and saved one CSV row; chose Lumen with that filter active; verified the filter cleared and Lumen remained selected after Storage → Apps.
- Parsed saved JSON: format `1.0.0`, nine apps, 235 related locations, scan timestamp retained. Parsed CSV: one Atlas Notes row, nine columns, UTF-8 BOM. Compact evidence: [native-app-export-ui.json](native-app-export-ui.json). Temporary exports were deleted after checking them.
- Active-window GUI on build 217 selected Aurora Studio through the chooser: the selected last row scrolled fully into view. Repeated chooser invocation also exposed a second open panel. A store-owned in-flight guard and disabled Choose app button now prevent concurrent panels.
- Build 218 follow-up issued Choose app twice consecutively: one Cancel returned directly to Apps, with no second panel. The normal button became available again. The release suite still passed all 85 tests; both release and QA packages passed strict deep signature verification.
- No removal plan was created by intake. No real cleanup was executed. The QA app and owned helper were closed; the user's Preview stayed running.

## Review and boundaries

Read-only self-review of the complete intake/export diff, tests and page-loading/selection call sites initially found no qualifying source defect. Subsequent GUI QA exposed **[P2] Prevent concurrent application choosers**, now fixed with one store-owned in-flight state. This is not an independent review or a complete security audit. The native chooser was manually exercised; direct Finder pointer dragging and real Launch Services Open With delivery still need manual coverage. Selection scrolling is also covered with a 1,000-row native table test.

Intake accepts one local `.app` URL and matches its standardized path against the scanned inventory. It does not enumerate an arbitrary dropped folder, automatically scan, or remove anything. Unsupported/unscanned applications receive a short explanation. CSV exports summary metadata; JSON preserves the detailed locations exactly. Spreadsheet formula-like text receives an initial text prefix following [OWASP CSV guidance](https://community.owasp.org/attacks/CSV_Injection); that is not a guarantee for every spreadsheet importer or later re-saving.

The comparison app continues to reuse the installed `0.1.6` daemon when available. New bundled-engine behavior is validated with the isolated QA helper, not inferred from the real-data window. Distribution signing, notarization and App Store sandboxing remain separate work.
