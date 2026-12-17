# Native macOS client

The SwiftUI/AppKit client uses the existing Go engine and the same scan, plan, approval and undo rules. There is no embedded web view. The `feat/native-workspace` branch reorganizes the native workspace around storage decisions rather than copying the web layout. It retains system typography, real window chrome and custom navigation, tables and disk maps. Previous comparisons remain on `feat/native-macos`, `feat/native-web-ui` and `feat/native-craft`.

## Release identity

Both Apple silicon and Intel releases keep the original `com.doguyilmaz.ebb` identifier. GoReleaser runs `scripts/macapp.sh` to package the SwiftUI executable at `Contents/MacOS/EbbDesktop` and the CLI at `Contents/Helpers/ebb`. Tapster signs and notarizes each app, then creates a separate DMG per architecture. The hub entry maps both Darwin archives, enables `app.disk_images` and links the CLI from the helper path.

Distribution builds check for updates hourly while ebb runs. Use **ebb → Check for Updates…** for an immediate check or turn off **Check for Updates Hourly** in the same menu. Installation requires confirmation.

Each architecture reads its own signed Sparkle feed beside its DMG. The hub entry needs `sparkle.key` and the matching `sparkle.public_key` from `packaging/SparklePublicKey` before publishing. Development builds omit the updater.

Local app-only builds use `cmd/ebb-desktop` with `-tags ebb_desktop`. The helper accepts authenticated requests over a private Unix socket. Swift checks the peer user and process before sending a credential. The engine shares scan, review, cleanup and restore operations with the web server. It opens no TCP listener. A running compatible service can still be reused.

Each DMG and Homebrew package uses `-tags ebb_native,nethttpomithttp2` to provide its linked terminal command, MCP, loopback API and background service. Only the standalone CLI embeds the local web frontend. To switch to these tools from a direct build, open the download link in Service settings, quit ebb and install the matching DMG. No service is installed automatically.

Run `go test -race -tags ebb_desktop ./cmd/ebb-desktop` for the socket protocol and `EBB_SMOKE_DESKTOP=1 scripts/native-smoke.sh` for the Swift integration. To test a packaged helper, pass its absolute path in `NATIVE_SMOKE_ENGINE`. The smoke script reads the transport from the app's Info.plist.

The default local build uses `com.doguyilmaz.ebb.desktop`. On first launch the release copies missing display, filter and Homebrew installation preferences from this local build, leaving the original settings intact. Review approvals and background monitoring stay separate.

## Local comparison build

Build with a Swift 6 toolchain, Xcode command line tools and the project’s Go toolchain:

```sh
EBB_NATIVE_VARIANT=refined scripts/native-app.sh 0.8.15 261
```

This creates `dist/native-refined/ebb Refined.app` with the separate identifier `com.doguyilmaz.ebb.desktop.refined`. It includes one app icon and the engine at `Contents/Helpers/ebb`. It does not install an app or background service. The version and build number are separate arguments. Preview `0.3.1` / `197` remains in `dist/native-preview`; the previous `0.3.0` / `194` Preview package is preserved under `dist/native-preview-194`; Studio `0.2.0` / `193` remains under `dist/native-studio` and on `compare/native-studio-193`.

The `studio` variant writes `dist/native-studio/ebb Studio.app`, the `craft` variant writes `dist/native-craft/ebb Native.app`, and the `desktop` variant writes `dist/native-web/ebb Desktop.app`. The default writes `dist/native/ebb.app`. Keep those comparison apps closed before rebuilding the corresponding variant.

## Apple Silicon distribution candidate

For a local Apple Silicon distribution candidate, the release build compiles both the desktop and its bundled helper for arm64 and checks both before signing. Pass the version and build number explicitly.

```sh
EBB_NATIVE_RELEASE=1 scripts/native-app.sh 0.8.698 944
```

The bundle is written to `dist/native-release/0.8.698-944-arm64/ebb.app`. Set `EBB_NATIVE_SIGN_IDENTITY` to a Developer ID Application signing identity to apply hardened runtime and secure timestamps to both executables.

```sh
scripts/packaging/make-dmg.sh dist/native-release/0.8.698-944-arm64/ebb.app
asc notarization submit --file dist/native-release/0.8.698-944-arm64/ebb-0.8.698-944-macos-arm64.dmg --wait
xcrun stapler staple dist/native-release/0.8.698-944-arm64/ebb-0.8.698-944-macos-arm64.dmg
xcrun stapler validate dist/native-release/0.8.698-944-arm64/ebb-0.8.698-944-macos-arm64.dmg
```

Build 944's DMG was accepted by Apple's notary service and the ticket was stapled. Gatekeeper accepted the DMG and the app copied out of it. The final DMG SHA-256 is `91e814967d87f21f9b6768642b7abf50d0b434d5234eb1f0b0a9b875e8c9b894`.

The copied helper passed eight packaged checks covering fresh scan and rescan, exact duplicate search, mixed review and discard, and removable APFS volume replacement. The source test run passed 1,470 Go tests, 1,411 XCTest cases with 9 skipped, and 405 Swift Testing cases. Gatekeeper and copy verification used a temporary Applications directory on the build Mac. The fresh-user permission and foreground accessibility checks are tracked separately.

Validate a fresh install, including the first scan and Full Disk Access prompt, before making a DMG public. The tag workflow uploads an archive per architecture. Tapster publishes these alongside the signed disk images.

### Direct Intel download

Build the Intel app with `EBB_NATIVE_RELEASE=1 EBB_NATIVE_RELEASE_ARCH=x86_64 scripts/native-app.sh 0.8.698 944`. Pass the resulting `dist/native-release/0.8.698-944-x86_64/ebb.app` to `scripts/packaging/make-dmg.sh --arch x86_64` after signing.

### Separate DMGs with terminal tools from a universal build

One Developer ID signed universal build can supply both DMGs. Thinning this build keeps the terminal tools. Use the direct builds above for the socket-only helper. The packager extracts the requested architecture from the app and helper in a temporary directory and verifies their signatures before creating the image. The original bundle stays intact.

```sh
scripts/packaging/make-dmg.sh --arch arm64 "$signed_universal_app"
scripts/packaging/make-dmg.sh --arch x86_64 "$signed_universal_app"
```

The output filenames end in `-macos-arm64.dmg` and `-macos-x86_64.dmg`. Omitting `--arch` selects arm64. Notarize, staple and validate each DMG separately. This local packaging step does not change the public Tapster feed.

### Optional local universal candidate

Pass the absolute path of the matching universal standalone CLI to verify its architectures, along with the version and build number. The app helper builds separately from source.

```sh
EBB_NATIVE_UNIVERSAL_HELPER="/absolute/path/to/ebb" scripts/native-app.sh 0.8.697 943
```

The resulting `dist/native-release/0.8.697-943/ebb.app` contains arm64 and x86_64 slices in both `Contents/MacOS/EbbDesktop` and `Contents/Helpers/ebb`. The script checks both architectures and verifies the nested signatures before publishing the bundle locally. It signs ad hoc by default. Set `EBB_NATIVE_SIGN_IDENTITY` to a Developer ID Application signing identity to apply hardened runtime and secure timestamps to the helper and app. Notarization and stapling follow signing.

Build 943 verified the macOS 12 deployment target in all four slices and completed the packaged native integration suite with the Developer ID signed helper. A temporary scan succeeded with the arm64 helper and with the x86_64 helper under Rosetta. The app and helper signatures passed strict verification again after a ZIP round trip.

## Native behavior and custom presentation

The interface uses San Francisco and system text rendering, with standard numeric figures and monospaced technical metadata. It does not bundle web fonts. Window controls, toolbar, input, focus, contextual menus and scrolling keep platform behavior.

A compact custom tool rail leaves the workspace open. The overview pairs a volume-capacity ring with a separate cleanup estimate, a clickable scanned-folder ring map, age distribution, category actions and recent changes. Volume capacity and scanned-folder bytes are explicitly separate. The review action opens understandable cleanup categories; extra category/history analysis stays under a disclosure.

An AppKit titlebar accessory shows the selected location, live scan phase and persistent completion/stopped result. Choose folder, Scan/Stop, Search and More stay in the native toolbar. Primary Scan requests full enumeration; Check for changes is separate and explains reused results. Selection and pending-review actions share a fixed footer, so content never moves when scanning or selecting. The minimum content size is 1200 × 740 points, with 14–15-point body text and 12–13-point metadata.

Capacity, overview map, age, cleanup-category, explorer-map, history and source charts can expand inside the current workspace pane. The tool rail and window stay in place. Restore layout or Escape returns to the mounted page with its scroll position intact. Folder drill-down, map mode, allocated/unique display and selection remain usable in expanded maps. Changing section or scan root dismisses the expanded chart. The native map forwards Escape even when it owns keyboard input.

The map workspace groups its five views in one compact mode strip. Breadcrumbs, display options and a readable folder list support drill-down without repeating the same large metric in the inspector. The workspace navigation has five primary tasks and a More menu for secondary analysis/history tools. File lists use AppKit’s virtualized table engine with custom column headings, two-line cells, file symbols, hover and selection drawing. They do not use the default striped Finder table. Size bars compare each item against the listed allocated space. Sorting, keyboard multiselection, cleanup checkboxes and folder-specific scroll positions preserve path identity.

Finding filters use a compact native segmented control. Cleanup categories lead to individual detections, evidence and exact paths; native group checkboxes support mixed selection and exclude ignored/manual-only items. App rows show real local icons loaded by a caching actor (96-pixel thumbnails, at most 256 entries), along with separate bundle/Library sizes and composition bars. These retain native list virtualization under custom row surfaces.

Disk maps retain Core Animation shape/text layers. Geometry is rebuilt for data or viewport changes, not pointer movement. Hover only changes layer opacity and the center readout; labels render at the current display’s backing scale. Shapes expose native accessibility actions. Folder transitions, tab selection and progress changes respect Reduce Motion.

Age distribution uses native SwiftUI bars with fixed label and value columns to keep narrow cards readable. History uses Swift Charts on macOS 13 and newer with a native SwiftUI fallback on macOS 12. Its date axis switches from clock time to calendar dates for scans spanning multiple days. Source flows use filled ribbons whose thickness follows one consistent byte scale across columns. The UI does not infer that the existing Go scanner becomes faster because the interface uses Swift.

## Engine lifecycle

The app discovers a running engine through the state directory’s `server.json`, validates its process and loopback endpoint, then authenticates requests with a header. With no running engine, it starts the bundled helper. Quitting stops only the helper it owns; an existing background service remains running.

Full Disk Access remains a macOS permission. Without it, protected folders may be outside the scan. The UI links to System Settings and explains the difference between allocated, unique, shared and not-visible space.

Page loads cancel superseded work and reject stale responses. Completed scan revisions invalidate cached results. Revisited sections and up to twelve folder snapshots are cached. File requests are capped at 2,000 rows; disk maps request at most 250 nodes and four levels. The overview map requests at most 100 nodes and three levels and no longer makes an unused children request. Decode work belongs to the `EbbClient` actor. Scan and operation progress have separate observable owners.

## Verification

```sh
make native-check
make native-smoke
```

The test suite covers transport, engine ownership, delayed-response navigation, invalidation, selection/draft persistence, sorting a 2,000-item data source, native map accessibility, retained geometry during hover, sunburst hit regions and source-flow conservation.

The smoke command starts a real Go server with a fresh temporary demo home. It exercises scan, findings, charts, ages, sources/packages, search/details, notes, app inventory, history/diffs, approval refusal, Trash, operation log, undo, duplicates, settings and events. Its temporary server and data are removed afterward.

Live GUI QA uses a separately identified sandbox app. User-facing comparison apps and their engines are left untouched. Assistant availability depends on the person’s Claude setup; service installation and origin revocation are not executed as part of visual QA. Actual execution on macOS 12 and distribution notarization have not been tested. Layout timings are diagnostic computations, not a measured frame-rate claim.

See [NATIVE-PARITY.md](NATIVE-PARITY.md) for the workflow map.

## Studio baseline validation (0.2.0 / 193)

All 39 release tests passed, including a regression check that age colors resolve using the window appearance even when the color was created under the opposite appearance.

Live review used the packaged release executable in a separately identified demo app. Open/light and dark themes were checked, including the age map/legend match, readable overview age rows, five explorer modes, 1 MB large-file filtering, native map drill-down, breadcrumbs, custom size bars, app icons and Library disclosures, and safety/category filters. A Downloads selection survived sorting and section changes. The rebuildable-items preview contained the same five demo findings while that unrelated path was selected. Both previews were cancelled; no cleanup ran.

The pane expansion follow-up was checked for all seven chart targets. Expanded folder drill-down kept its path when restored, Escape restored the layout, section navigation dismissed focus, and an overview scrolled to the bottom returned to the same scroll position. Toolbar location/scan time now occupy separate single lines. The test suite also covers focus invalidation on a new root and native-map Escape handling. The packaged release was additionally checked in the light theme for expanded treemap/icicle switching and the map context menu: Details opened the expected sheet, and Escape closed the sheet while retaining the expanded map. The QA app was then closed.

The package is version `0.2.0`, build `193`, with a macOS 12.0 minimum and weak-linked Charts. Both release and QA bundles passed strict signature verification. These checks cover behavior and visible layout, not a measured frame-rate claim.

## Previous native polish validation (0.3.1 / 197)

The release Swift suite passes 52 tests. Go passes 383 tests across 33 packages, plus 209 race tests across the changed engine/server packages; `go vet` passes. Web typecheck, production build and 70 tests pass. The native integration smoke passes against a fresh generated home. See [the overnight development record](../docs/OVERNIGHT-2026-11-13.md) for reproduced failures, measured working-tree cost and live native QA coverage.

Published scan trees remain stable during incremental scanning, cleanup and restore; edits publish after saving. Cleanup metadata follows the resulting tree. Trash receipts record and verify the final item identity before restore, and macOS/Linux restores atomically refuse destination replacement. Older receipts require manual restore in Finder. Native Activity offers Show in Trash for those receipts.

Page cancellation preserves the presented folder, clears abandoned navigation intent and leaves cached large-file filters usable. Optional history comparison no longer blocks the overview's core content. Native table headers convert their geometry from the actual AppKit table and update after column resizing; dates have room beside numeric counts.

This preview still reuses an existing engine when one is running. The installed service was observed at `0.1.6` and has deliberately not been restarted. The new helper behavior is verified with an isolated QA engine. Fully automatic selective app removal requires `selective-app-removal-v1`; an older engine is detected and the action is disabled.


## Earlier workspace validation

The current release Swift suite passes 62 tests. Go passes 386 tests across 33 packages, plus 140 focused race tests and `go vet`. The native integration smoke passes against a fresh generated home. Native GUI QA covers full scan, unchanged checks, cancellation while navigating, fixed selection/review, chart drill-down/expansion, readable small ring labels, settings disclosures, light/dark appearance and narrow-window layout. See [the design and verification record](../docs/NATIVE-WORKSPACE-DESIGN.md) for measured scope and limitations. The existing Preview app and installed daemon remain untouched.

## Current apps workflow (0.6.0 / 218)

The release Swift suite passes 85 tests. Apps now supports a native application chooser, a single-app file-URL drop, Finder/Open With URL intake, persistent selection across navigation, and local export of the visible list. CSV contains one summary row per app; JSON retains exact related-file locations and scan provenance. Encoding and atomic file writing run on an actor. Choosing an app only selects a scanned app; it never creates a removal plan.

Native GUI QA on build 216 exercised chooser selection, JSON export, filtered CSV export, clearing an incompatible filter when another app is chosen, and selection retained after visiting Storage. The saved files were parsed and checked, then removed. Build 217 verified scrolling to a programmatically chosen offscreen row and exposed concurrent chooser panels; build 218 guards that operation. The file-provider bridge is unit-tested; direct Finder pointer dragging and Launch Services Open With delivery remain manual QA gaps. See [the intake/export record](../docs/qa/native-app-intake-export.md).

The installed `0.1.6` engine is still reused when present. The new helper and selective app-data removal/restore were tested in isolated fixtures; no installed daemon was replaced and no real app was removed. [Coverage and remaining work](../docs/NATIVE-COVERAGE.md) tracks the reference capabilities without claiming full parity.

Build `0.6.1` / `219` aligns native state-directory discovery with the Go helper's `XDG_STATE_HOME` handling and limits app-related suggestions to scanned folders. It also supports portable apps in scanned Desktop/Downloads/selected folders and individual bundle scans, without listing embedded helpers. All 87 Swift tests, the full Go suite, focused app/cleanup/detection race checks and Go vet pass. [Scope/runtime record](../docs/qa/native-app-scope-and-runtime.md).

## Native background items (0.7.0 / 221)

More and Quick actions now open a Swift/AppKit background-helper inventory. It reads user/system third-party LaunchAgents and LaunchDaemons on an actor, preserves source identity, distinguishes unavailable files from unverified names, and hands login permissions to the public macOS settings API. It does not claim live running state or automatically disable/remove a helper. The custom native table, filters, search, local refresh and Cmd-R are independent of the installed engine version.

All 95 release Swift tests pass. Active light/dark GUI checks, malformed/symlink/special-file fixtures, portable-app discovery and 61 navigation cycles are recorded in [the background-items QA record](../docs/qa/native-background-items.md), including the limits of the memory measurements. Reference parity, wider maintenance actions and distribution work remain tracked in [the coverage ledger](../docs/NATIVE-COVERAGE.md).

## Current chart correction (0.7.1 / 222)

All 96 release Swift tests pass. The native map now clears an old hover readout and tooltip when the same folder receives refreshed data. The failing-before/passing-after fixture and packaged in-pane expansion, drill-down, Escape and scan-refresh checks are recorded in [the chart refresh QA record](../docs/qa/native-chart-hover-refresh.md). App details also avoid suggesting a home-folder scan after one has already completed.

## Current table polish (0.7.1 / 225)

All 97 release Swift tests pass. Folder counts appear once, numeric values align with the row, large counts have more room, and accessible sort headers announce their direction. Switching from Files sorting to Large files now selects descending Size and preserves selected paths. [Native table QA](../docs/qa/native-table-readability.md) records the reproduced failure and packaged GUI follow-up.

## Warm app inventory matching (0.7.2 / 226)

Library names are normalized once per inventory rather than once per app. A synthetic 250-app / 10,000-preference benchmark improved from median 247.5 ms to 80.4 ms, with 96.25% fewer allocated bytes per call. This is a warm function benchmark, not a disk scan or UI speed claim. See [measurement and limits](../docs/qa/native-app-matching-performance.md).

## Known app data (0.7.3 / 227)

Chrome stable and VS Code stable now include explicit default data locations when scanned, even after renaming their bundles. Shared editor data stays kept; top-level home-folder protection remains intact. Parent/child data claims by different apps are treated as shared. See [scope, failing fixtures and native review](../docs/qa/native-known-app-data.md).

## Kept-file readability (0.7.4 / 228)

Protected app-data explanations now retain readable system label contrast in light and dark appearance, and their disabled controls announce “kept” rather than inviting removal. [Native verification](../docs/qa/native-app-kept-readability.md).

## Duplicate review clarity (0.7.5 / 229)

Duplicate rows separate file names from their locations, and saved search metadata no longer appears to follow a changed size setting. Keep choices update the selected-copy byte estimate and safely fall back when a preferred path disappears. Trash-only review plans name their actual operation in every context. All 101 release Swift tests, full Go tests/vet, focused duplicate/app/server race checks, API generation, TypeScript typecheck and packaged-engine native smoke pass. [Native verification and limits](../docs/qa/native-duplicates-review.md).

## Engine identity and reconnect (0.7.6 / 230)

Bundled helpers retain their app path, identify their native parent through Darwin libproc and associate service definitions with the containing app’s bundle ID. The native Help menu names the engine’s actual permission target. Reconnect re-discovers the process/token, clears cached capabilities and keeps compatible selections even when the saved scan is unchanged. Connection startup is shared across windows, and duplicate activity is fetched without loading saved groups.

All 106 release Swift tests, the complete Go suite, sys/service/app/server race checks, Go vet and the packaged-engine integration smoke pass. Native GUI checks verified Help, owned-helper exit/reconnect with the same saved scan and selections, and the installed legacy engine’s disabled app-removal state. The existing daemon and Preview were preserved. Automatic service upgrade still requires an atomic idle/handoff design. [Evidence and limits](../docs/qa/native-engine-identity-and-reconnect.md).

## Native duplicate groups at scale (0.7.7 / 234)

Duplicate copies now use a virtual AppKit outline with custom file rows, collapsible group headings and native Keep controls. A single large group no longer constructs every SwiftUI copy row. Keep changes refresh visible controls without reloading the list; returning from another section retains the scroll position and choice. Full locations, context menus and Finder actions remain available.

All 111 release Swift tests pass. A 2,000-copy QA result verified final-copy access, direct Keep selection and pane-scroll retention; the original two-copy result was restored and its Trash review contained only the extra copy. Final light/dark checks verified the visible selection indicator. The packaged helper exactly matches the passing integration smoke. [Recorded observations and limits](../docs/qa/native-duplicate-scale.md).

## Verified duplicate removal (0.7.8 / 237)

Duplicate review names the shown search and kept copies; the engine derives the extras and checks stable-read metadata before review and execution. Edited targets or missing/edited keepers are refused. Legacy results require a fresh search, and old engines cannot receive a path-only fallback. Ordinary regular-file plans also refuse files edited after review. Native stale results recover inline through **Search again**.

GUI review found and fixed a stale Keep indicator after a new search. Final checks verified both the reset default and an explicit Keep against the actual review plan. All 116 release Swift tests, 72 web tests, full Go tests, focused race checks, vet, typecheck/build and final packaged-helper smoke pass. No GUI cleanup or installed-service upgrade was performed. [Evidence and limits](../docs/qa/native-verified-duplicate-removal.md).


## Native maintenance (0.8.0 / 239)

Maintenance adds a reviewed Finder-preview refresh using fixed macOS tools from Swift, with inline progress/result, cancellation, timeout and owned-child shutdown. Demo is preview-only. More, Navigate, command search and Quick actions provide access; Spotlight guidance links Apple's current instructions and background items remain available.

All 130 release Swift tests and the exact packaged-helper integration smoke pass. GUI checks verified the page and review in light/dark appearance, menu entry points, Escape and the Demo execution guard. Real host cache reset/recovery and privileged maintenance remain explicit verification/scope gaps. [Evidence and limits](../docs/qa/native-maintenance.md).


## Native task search (0.8.1 / 245)

Toolbar search and Cmd-K now open a native search panel with grouped task/page/disk/file results, ordinary task aliases, native keyboard input and a virtual table. All existing pages and actions remain available. Query identity rejects stale file responses, and selected actions open after the search closes.

All 150 release Swift tests and the exact packaged-helper smoke pass. Live light/dark QA verified retained titles after keyboard selection, app-task navigation, Help and exact file-detail handoff, empty results, Escape and reopening. QA returned to Light and exited; Preview and the installed daemon were preserved. Backend large-scan search performance remains separate work. [Evidence and limits](../docs/qa/native-task-search.md).


## Recorded-file search (0.8.2 / 246)

The engine now ranks matches across the whole recorded tree, fixing omission of larger files beyond the first 100,000 matches. A bounded result heap, query-owned name buffer and request cancellation reduce warm search cost. A million-file synthetic common query improved from median 118.59 ms / 92,360,216 allocated bytes to 25.68 ms / 11,032 bytes over five samples. This excludes physical scanning, cold loading and UI rendering.

All 387 Go root tests, 155 focused race checks, vet and exact packaged-helper smoke pass. Native QA verified substring/glob results, exact file-detail handoff and Engine 0.8.2. Swift/web source and the installed legacy service are unchanged. [Measurement, correctness and remaining limits](../docs/qa/native-file-search-performance.md).


## Cooperative engine shutdown (0.8.3 / 247)

The daemon now waits for HTTP and background operation completion before returning. A shared shutdown gate rejects new heavy work, cancels owned background scans/searches and waits through persistence and completion callbacks. Late cancellation registration and watcher shutdown are handled explicitly.

All 394 Go root tests, 134 focused race checks, vet and exact packaged-helper smoke pass. Native QA confirmed Engine 0.8.3 and normal idle exit with no owned QA process left. Installed legacy service and Preview were preserved. Atomic handoff and forced restart paths remain separate work. [Reproduction, scope and limits](../docs/qa/native-engine-shutdown.md).

## Shared operation ownership (0.8.4 / 249)

Updated engines serialize heavy work through a common, nonblocking operation lease and refresh the saved base before incremental work or cleanup. This prevents a later cooperating cleanup writer from restoring removed paths from its older cache. Expected contention is shown inline in the native scan status, with a usable retry and no generic error modal. All 402 Go root tests, 147 focused race tests, vet, 153 release Swift tests, strict package signatures and exact packaged native smoke passed. Isolated light/dark QA verified refusal and successful full-scan retry. See [the evidence and limits](../docs/qa/native-shared-operation-ownership.md). The installed legacy service remains unchanged; atomic engine handoff and native update/recovery are still separate unfinished work.

## Idle engine handoff (0.8.5 / 250)

A machine-token-only, 30-second prepare/abort/commit protocol now reserves an idle updated engine, refuses live pending reviews and prevents late plan registration. Abort or expiry reopens work; commit acknowledges and drains the owning server normally. All 414 Go root tests, 159 focused race tests, vet, strict signatures, ordinary packaged native smoke and an exact packaged foreground-process handoff probe pass. Native QA confirmed Engine 0.8.5 and normal idle quit. This is not yet an automatic service update: discovery/bootstrap ownership, launchd staging/rollback and native update/review UX remain open. [Evidence and limits](../docs/qa/native-idle-engine-handoff.md), [next implementation steps](../docs/NATIVE-ENGINE-REPLACEMENT.md).

## Engine startup ownership (0.8.6 / 252)

The engine now owns bootstrap, token creation, serving/drain and matching discovery cleanup under one lifetime lease. Waiting daemons separately own their status. Native concurrent launchers identify the actual child PID/port and reuse the winning engine instead of showing a port-conflict error or mislabelling it as owned. All 425 Go root tests, 170 focused race checks, vet, 155 release Swift tests, strict signatures and exact packaged smoke pass. Five native launcher pairs cover fresh/dead discovery and same/different ports; owner reconnect and reused-window quit preserve the running helper. Owned SwiftPM intermediates were removed after verification. Service definition swap/rollback and native update UX remain open. [Evidence and limits](../docs/qa/native-engine-startup-ownership.md).


## Coordinated service changes (0.8.7 / 253)

Native service actions start the bundled helper's detached controller, so they can track progress and restore the saved setup after HTTP disconnects. Updated cooperating services require idle work and no live local pending review before replacement; older or unknown live services are refused. Candidate preflight, a continuous cross-process transition lease, staged definitions, exact old-process shutdown and replacement verification replace the former forced restart path. Failed activation restores the previous definition/launch/login state; retained recovery backups can be retried from the app or `ebb daemon recover`. Interrupted-controller status is detected through the lease rather than an arbitrary progress timeout. Expected scan contention stays inline without a popup or content jump.

The final full/race, Swift, web and packaged checks are recorded with [native observations and launchd fixture limits](../docs/qa/native-service-transition.md). The installed legacy service and Preview remain unchanged. This is definition/launch-state recovery; old binary retention, a live launchd QA account and distribution validation remain open.


## Saved cleanup reviews (0.8.8 / 254)

The fixed workspace footer opens saved local, assistant and terminal reviews with meaningful subjects and execution state. Review later keeps the review reachable; Discard review changes no files or underlying selections. Approved client requests stay visible until execution, expiry or explicit discard. A running review cannot be discarded or approved again. Legacy engines keep approval compatibility and cannot receive an unsupported discard request.

The review sheet uses readable file names/actions, exact selectable location details and a bounded initial size that stays stable through execution and results. Native NSPopover close completion coordinates return to the sheet; Escape closes a detail before the review. Review-only events refresh the queue without rebuilding the file page, and connection-scoped capability reads avoid duplicate per-page health requests. See [native review evidence and limits](../docs/qa/native-review-lifecycle.md). Reviews remain engine-memory state with a ten-minute lifetime; durable transfer across engine shutdown is separate work.

## Partial cleanup results (0.8.9 /255)

A cleanup that stops after changing a file keeps its completed receipts and explicitly lists items not processed. The result remains a result: it offers no repeat execution of the consumed plan. Unprocessed and unrelated selections remain available for a new review. If history could not be written, the exact Trash location is available in Finder; the app does not promise a history-based Undo that was never saved. Native and web clients retain matching results alongside the HTTP failure, while ordinary API requests still fail normally. See [partial-cleanup evidence and limits](../docs/qa/native-partial-cleanup.md).

## Native table scroll lifecycle (0.8.10 /256)

Saved folder positions now restore after native document layout. Consecutive updates retain the pending target, temporary reload offsets do not replace it, and shortened data clamps through AppKit. The regression uses the same native table factory as the app; no timer or animation was added. Native map ownership and finite memory observations are recorded with [scope and limits](../docs/qa/native-scroll-lifecycle.md). [Browse coverage follow-ups](../docs/NATIVE-BROWSE-COVERAGE.md) remain active.

## Small-file Browse and deliberate cleanup (0.8.11 /257)

List now includes small files through a bounded native metadata query. Filtering searches the complete folder before the result limit; Show more expands the initial list. Allocated disk size is distinct from cleanup's conservative reclaimable estimate. Details, review, Trash and Put back work for compacted small files, and cleanup refreshes their containing folders rather than leaving stale aggregate totals.

Highlighting or opening a row no longer adds it to cleanup. Tick a checkbox, use Space on highlighted rows, or choose the bulk context action. Return opens a folder or file details. Deliberate choices survive folder navigation; old rows cannot perform native actions while fresh data loads. The table retains its previous document until the new data is ready, preserving saved scroll positions. See [native Browse evidence and known limits](../docs/qa/native-browse-small-files.md).

## Incremental scan synchronization (0.8.12 /258)

The native engine observes a private filesystem marker before acknowledging a quick check, propagates cancellation and fully scans when that acknowledgement is unavailable. File notifications map back to their containing folders; replaced watched roots trigger enumeration. Selected folders receive no marker writes. An unchanged quick result now says “No changes reported”; primary Scan still reads every accessible folder. FSEvents remains advisory, including under heavy load. [Tests, finite comparisons, native component renders and the pending live-window check](../docs/qa/native-scan-freshness.md) describe the practical improvement and its limits.

## File and folder details (0.8.13 /259)

Details use a stable native sheet with persistent Finder, folder browsing and cleanup-selection actions. Folder metadata sits beside the six-bucket age chart. Location, largest items, findings and optional assistance expand when needed; existing notes stay visible. Age failures have a separate retry, and delayed detail/age responses cannot replace a newer request. See [native detail evidence and remaining live QA](../docs/qa/native-path-details.md).

## Saved-review presentation ownership (0.8.14 /260)

The review list tracks its presenting window and the native popover close lifecycle. Reopening during a close waits for AppKit's completion; a late close from another window cannot consume a pending choice. Removing the toolbar releases the hosted content, disconnects its action and cancels its pending review read. Review reads also check their window and connection before publishing results or errors. [Controlled regressions and live-UI limits](../docs/qa/native-review-popover-ownership.md) record the verification scope.

## App detail actions and file-list lifecycle (0.8.15 /261)

App details keep running-app and connection guidance beside the review action in a stable footer. Connection instructions remain available on demand; data-only selections say Review app data. Protected groups start collapsed with a kept label, retain every path, and remember manual expansion during refresh. The native file outline preserves its highlighted file by identity and disconnects bindings/actions during teardown. [Native app-detail evidence and remaining GUI work](../docs/qa/native-app-detail-refinement.md) records the scope.
