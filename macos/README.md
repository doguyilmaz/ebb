# Native macOS client

The SwiftUI/AppKit client uses the existing Go engine and the same scan, plan, approval and undo rules. There is no embedded web view. The `feat/native-studio` branch reorganizes the native workspace around storage decisions rather than copying the web layout. It retains system typography, real window chrome and custom navigation, tables and disk maps. Previous comparisons remain on `feat/native-macos`, `feat/native-web-ui` and `feat/native-craft`.

## Local comparison build

Build with a Swift 6 toolchain, Xcode command line tools and the project’s Go toolchain:

```sh
EBB_NATIVE_VARIANT=studio scripts/native-app.sh
```

This creates `dist/native-studio/ebb Studio.app` with the separate identifier `com.doguyilmaz.ebb.desktop.studio`. It includes one app icon and the engine at `Contents/Helpers/ebb`. It does not install an app or background service. The default version is `0.2.0`; the build number is a separate integer. Explicit values can be passed as `scripts/native-app.sh 0.2.0 193`.

The `craft` variant writes `dist/native-craft/ebb Native.app`; the `desktop` variant writes `dist/native-web/ebb Desktop.app`; the default writes `dist/native/ebb.app`. Keep those comparison apps closed before rebuilding the corresponding variant. Distribution signing, notarization and universal packaging remain separate release work.

## Native behavior and custom presentation

The interface uses San Francisco and system text rendering, with rounded numeric figures and monospaced technical metadata. It does not bundle web fonts. Window controls, toolbar, input, focus, contextual menus and scrolling keep platform behavior.

A compact custom tool rail leaves the workspace open. The overview pairs a volume-capacity ring with a separate cleanup estimate, a clickable scanned-folder treemap, age distribution, category actions and recent changes. Volume capacity and scanned-folder bytes are explicitly separate. The rebuildable-items action prepares only those findings for review; it does not silently add the global selection.

The native toolbar uses a bounded single-line location label. Scan time is shown in the status bar and the location tooltip, so a two-line title cannot collide with compact window chrome.

Capacity, overview map, age, cleanup-category, explorer-map, history and source charts can expand inside the current workspace pane. The tool rail and window stay in place. Restore layout or Escape returns to the mounted page with its scroll position intact. Folder drill-down, map mode, allocated/unique display and selection remain usable in expanded maps. Changing section or scan root dismisses the expanded chart. The native map forwards Escape even when it owns keyboard input.

The map workspace groups its five views in one compact mode strip. Breadcrumbs, display options and an inspector with proportional folder bars support drill-down without repeating the same large metric in the inspector. The workspace navigation has its own animated selection surface. File lists use AppKit’s virtualized table engine with custom column headings, two-line cells, file symbols, hover and selection drawing. They do not use the default striped Finder table. Size bars compare each item against the listed allocated space. Sorting, keyboard multiselection, cleanup checkboxes and folder-specific scroll positions preserve path identity.

Finding filters show color-coded size/count summaries for each safety category. App rows show real local icons loaded by a caching actor (96-pixel thumbnails, at most 256 entries), along with separate bundle/Library sizes and composition bars. These retain native list virtualization under custom row surfaces.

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

## Recorded validation for this branch

All 39 release tests passed, including a regression check that age colors resolve using the window appearance even when the color was created under the opposite appearance.

Live review used the packaged release executable in a separately identified demo app. Open/light and dark themes were checked, including the age map/legend match, readable overview age rows, five explorer modes, 1 MB large-file filtering, native map drill-down, breadcrumbs, custom size bars, app icons and Library disclosures, and safety/category filters. A Downloads selection survived sorting and section changes. The rebuildable-items preview contained the same five demo findings while that unrelated path was selected. Both previews were cancelled; no cleanup ran.

The pane expansion follow-up was checked for all seven chart targets. Expanded folder drill-down kept its path when restored, Escape restored the layout, section navigation dismissed focus, and an overview scrolled to the bottom returned to the same scroll position. Toolbar location/scan time now occupy separate single lines. The test suite also covers focus invalidation on a new root and native-map Escape handling. The packaged release was additionally checked in the light theme for expanded treemap/icicle switching and the map context menu: Details opened the expected sheet, and Escape closed the sheet while retaining the expanded map. The QA app was then closed.

The package is version `0.2.0`, build `193`, with a macOS 12.0 minimum and weak-linked Charts. Both release and QA bundles passed strict signature verification. These checks cover behavior and visible layout, not a measured frame-rate claim.
