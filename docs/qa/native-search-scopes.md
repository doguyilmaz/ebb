# Native task and file search

Sources: `1fed36b` (scopes and task handoff), `c8a0248` (workspace appearance).

## Problem and behavior

The initial command panel mixed tasks, pages, disks and file matches in a long list. It now has All, Tasks, Files and Pages & disks scopes, with the full existing catalog retained. Changing scope preserves the query, immediately retires old file results/selection and keeps the same native search field, table and fixed 640 × 556 panel. Files explains the last-scan boundary; before a scan it offers the existing location chooser. The native list remains 420 points tall. No slide, bounce, timer, identity replacement or conditional panel resize was added.

Quick actions retains all nine grouped tasks and existing utility actions, and adds Search. The originating window is retained as the command owner; search opens only after native popover dismissal. Replayed dismissal callbacks cannot reopen it. No command bypasses the existing task or review destinations.

Task/page queries do not issue file searches. Query/scope changes invalidate the request epoch, so even a late response delivered without cancellation cannot populate a different scope. A disconnected service is reported as unavailable instead of no matching files. The empty error state offers retry; task navigation remains usable.

Live baseline352 showed a dark command panel while the workspace preference and main window were light. Toolbar AppKit appearance can differ from its SwiftUI environment. The native presenter now takes the environment's actual color scheme, with the parent window as fallback, including updates to an open panel.

## Automated evidence

`/tmp/ebb-search-354-final-tests.log`: **38 XCTest functions plus 16 Swift Testing functions passed**, zero failures. The filter includes Palette, QuickAction and CommandConnection suites.

- Both appearances: five same-host scope transitions preserve field/table identity, query, placeholder, 420-point results viewport, panel bounds and expected filtered rows.
- Catalog partition preserves all destinations; everyday task aliases, literal names, keyboard navigation and group-heading refusal remain covered.
- Held response after scope change is rejected without relying on task cancellation. Tasks and Pages & disks issue no file requests. Returning to Files can fetch the same query again.
- Disconnected search reports failure and can recover; Tasks stays available without a service.
- Quick actions search waits for dismissal, assigns the correct owner and runs once. Detached/retired-window actions and hosted-store release remain covered.
- Native toolbar/environment appearance mismatch is exercised for both color schemes.
- Existing connection-change tests protect unrelated settings, scan, duplicate and review commands from retired responses.

## Live/package verification

Prepared **0.8.108 /354**, source `c8a0248`; Swift release build 59.91 seconds. App and bundled helper were rebuilt and strict signatures verified. This is a local ad-hoc comparison package, not a notarized distribution claim. Intermediate353 remains preserved and lacks the appearance correction.

Live354 in the isolated SampleDisk QA app verified:
- Command panel now follows the light workspace; All, Tasks, Files and Pages & disks controls are visible and accessible.
- Files starts with a concise prompt; searching Landscape returns the two owned PNG copies. Switching to Tasks preserves that query and removes file results.
- “remove app” yields the intended task; Return opens Apps. No removal was performed.
- Quick actions → Search works through native dismissal using the focused Search button and Space.
- Pages & disks + Settings yields the page only. Returning to Files and using Down → Return opens the exact Copies/Landscape.png detail; Escape dismisses it.

Live captures corroborate these interactions, not physical frame-time measurements. The full Quick actions popover extends beyond the parent-window capture; screen-edge placement is not established by that clipped capture. The keyboard handoff is verified, while whole-popover visual acceptance remains open.

`/tmp/ebb-354-bound-smoke.log`: packaged helper capture/catalog/bound scan/rescan, canonical-home findings and replacement rejection passed. **80 previous bundles /400 exact files** and all six PNG/PDF fixtures remain unchanged. The QA executable's non-signature payload matches the package; its ad-hoc re-signing changes the signature and its two recorded lengths, as expected for the QA bundle identifier. QA helper bytes match exactly; both app signatures pass.

After all owned build/test/smoke processes completed, open-file and root-identity checks permitted deletion of only `/private/tmp/ebb-search-353-build` and `/private/tmp/ebb-search-353-go-cache`: 1,363,423,232 allocated bytes, 12,726 files. Comparison apps and shared caches were preserved.

## Keep searches and actions tied to their scan

Build **0.8.228 /474** carries the ebb workspace colors, dividers and selection treatment into Quick actions and Search. The native search field and result table remain mounted while scope and source change. Quick actions shows the full last-scan path beside Check for changes. Search shows the scanned folder name, with the full path available through accessibility and help.

| Before | After | What this helps the user do |
| --- | --- | --- |
| Check for changes could reach the engine’s default scan from Search on first run | The result explains that a location must be chosen and opens the existing location chooser | Choose the scope before reading a disk |
| A delayed action read the latest root after its popover closed | Search and Quick actions carry the connection and scan they showed | Check the location they originally selected |
| An unchanged search term could keep results from the previous scan | Source changes rerun the same term and retire the previous selectable rows immediately | Keep typing and open only results from the current source |

[Quick actions in dark appearance](native-quick-actions-474-space-dark.png)

Search responses now report the ID of the snapshot that supplied the items. The app rejects a different ID before publishing rows. Older helpers omit this field and continue to use the local connection and scan checks. Opening a file also rechecks the displayed source and the Browse destination after the palette dismisses.

| Foreground check | Evidence |
| --- | --- |
| First run starts without a scan | Quick actions disables Check for changes and explains how to make it available |
| Quick actions opens Search and Return chooses the requested action | A matching row opens the location chooser. Cancel returns to Storage and the engine still has no scan |
| Search reopens from the keyboard | Command-K and Escape reopen and dismiss the palette from the unchanged first-run screen |
| A new scan arrives while an existing query stays open | The Blue Archive result gives way to Green Archive, the `tide` query and search focus remain, and Return opens the new file’s detail |

Two 26-step Argent replays passed the first-run route. A separate foreground test used two sandbox folders, each containing one 2 MiB file. The exact bundled helper reported the expected scan ID and one search item for each source. After the second scan, the open palette showed only `tide-current.mov`. Return opened its file details in Green Archive. Both fixture files matched their initial hashes. No personal file operation ran.

The Quick actions view measured 440 × 447 points with no scrolling for all three groups in light and dark. Native placement stayed inside the visible screen at the two tested trailing window positions. The full suite passed 867 XCTest cases and 277 Swift Testing cases, with six opt-in skips. All 30 Go packages, the app and server race suites, the web client type check and 91 web tests passed. The exact packaged helper also passed the native integration suite, including scan, protected approval, Trash and restore. The previous comparison app's metadata and executable hashes were preserved. VoiceOver speech, small secondary displays and physical frame timing remain open.

The warm million-entry engine benchmark took five samples per query on the M2 Pro. Median times in milliseconds were 25.97 → 26.61 for common, 31.96 → 33.01 for rare, 25.93 → 26.09 for missing and 10.88 → 10.69 for glob. Allocation counts were identical for each query. These measurements cover the engine lookup, without HTTP serialization or UI frame timing.

## Limits and remaining work

This is a task-finding and native presentation improvement, not whole-product UX acceptance. No whole-app latency/frame-time/leak claim is made. Broader Quick actions/Spotlight design, first-open/loading/error matrices, large-library performance and all seven parent workstreams remain open in `NATIVE-REMAINING.md`. The separate duplicate first-paint issue remains unresolved. No real user files were removed.
