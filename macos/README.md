# Native macOS client

The SwiftUI/AppKit client uses the existing Go engine and the same scan, plan, approval and undo rules. There is no embedded web view. The `feat/native-craft` branch keeps the web workflows while using system typography, real window chrome and custom navigation, tables and disk maps. Previous comparisons remain on `feat/native-macos` and `feat/native-web-ui`.

## Local comparison build

Build with a Swift 6 toolchain, Xcode command line tools and the project’s Go toolchain:

```sh
EBB_NATIVE_VARIANT=craft scripts/native-app.sh
```

This creates `dist/native-craft/ebb Native.app` with the separate identifier `com.doguyilmaz.ebb.desktop.craft`. It includes one app icon and the engine at `Contents/Helpers/ebb`. It does not install an app or background service. The default version is `0.2.0`; the build number is a separate integer. Explicit values can be passed as `scripts/native-app.sh 0.2.0 191`.

The `desktop` variant writes `dist/native-web/ebb Desktop.app`; the default writes `dist/native/ebb.app`. Keep those comparison apps closed before rebuilding the corresponding variant. Distribution signing, notarization and universal packaging remain separate release work.

## Native behavior and custom presentation

The interface uses San Francisco and system text rendering, with rounded numeric figures and monospaced technical metadata. It does not bundle web fonts. Window controls, toolbar, input, focus, contextual menus and scrolling keep platform behavior.

The workspace navigation has its own animated selection surface. File lists use AppKit’s virtualized table engine with custom column headings, two-line cells, file symbols, hover and selection drawing. They do not use the default striped Finder table. Sorting, keyboard multiselection, cleanup checkboxes and folder-specific scroll positions preserve path identity.

Disk maps retain Core Animation shape/text layers. Geometry is rebuilt for data or viewport changes, not pointer movement. Hover only changes layer opacity and the center readout; labels render at the current display’s backing scale. Shapes expose native accessibility actions. Folder transitions, tab selection and progress changes respect Reduce Motion.

Age and history plots use Swift Charts on macOS 13 and newer. macOS 12 keeps native SwiftUI fallbacks. Source flows use filled ribbons whose thickness follows one consistent byte scale across columns. The UI does not infer that the existing Go scanner becomes faster because the interface uses Swift.

## Engine lifecycle

The app discovers a running engine through the state directory’s `server.json`, validates its process and loopback endpoint, then authenticates requests with a header. With no running engine, it starts the bundled helper. Quitting stops only the helper it owns; an existing background service remains running.

Full Disk Access remains a macOS permission. Without it, protected folders may be outside the scan. The UI links to System Settings and explains the difference between allocated, unique, shared and not-visible space.

Page loads cancel superseded work and reject stale responses. Completed scan revisions invalidate cached results. Revisited sections and up to twelve folder snapshots are cached. File requests are capped at 2,000 rows; disk maps request at most 250 nodes and four levels. Decode work belongs to the `EbbClient` actor. Scan and operation progress have separate observable owners.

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

All 35 release tests passed. Live sandbox QA confirmed the custom table’s first-row/header alignment, checkbox selection through name sorting, custom navigation, native disk-map accessibility drill-down, source ribbons, timeline rendering and blocked-plan review. The sample app was then closed. These checks do not change the user’s files or existing comparison apps.

The packaged app retains a macOS 12.0 minimum; Charts is weak-linked and guarded by availability checks. The preview bundle passes strict signature verification.
