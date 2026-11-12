# Native macOS client

The native client uses SwiftUI and the existing Go engine. It uses the web client’s IBM Plex typography, neutral surfaces, ink controls and chart palette in native SwiftUI/AppKit components. Nine top tabs replace the global sidebar. It presents disk charts, file search and details, findings, apps, duplicates, sources/packages, history comparisons, cleanup review, activity and settings. There is no embedded web page.

The minimum deployment target is macOS 12. Build with a Swift 6 toolchain, Xcode command line tools, the project's Go toolchain, and Bun.

```sh
EBB_NATIVE_VARIANT=desktop scripts/native-app.sh
```

The comparison build is written to `dist/native-web/ebb Desktop.app` (`com.doguyilmaz.ebb.desktop.webui`). Without the variant, `make native` writes `dist/native/ebb.app`. It contains one app icon and a backend at `Contents/Helpers/ebb`. The default marketing version is `0.2.0`; the build is a separate integer. Explicit values can be passed to `scripts/native-app.sh 0.2.0 42`.

This is a local preview build for the current Mac's architecture. It does not replace `/Applications/ebb.app`, install a launch agent, or publish a release. Distribution signing, notarization and universal packaging remain separate release work. Both clients use the same Go scanner and cleanup rules; the native interface does not imply a faster scanner.

## Engine lifecycle

The app discovers a running engine through `~/.local/state/ebb/server.json`. It checks the process and loopback health endpoint before reading `ui-token`. Requests carry the token in the Authorization header.

When there is no running engine, the app starts its bundled helper on `127.0.0.1:47340`. Quitting stops only a helper it started. An existing background service keeps running. A cleanup in progress must finish before the app quits; the backend also waits for an in-flight item to finish and be logged during shutdown.

Full Disk Access is the same macOS requirement as for the existing app. Without it, a scan can proceed but some protected folders remain outside its view. The UI provides a link to the relevant settings.

## Verification

```sh
make native-check
make native-smoke
```

The smoke command starts a real Go server with a fresh demo home and exercises the Swift transport: scan, findings, special-character paths, chart slices, ages, sources/packages, presets, file search/details, notes, app inventory, history/diffs, approval refusal, Trash, operation log, undo, duplicates, settings, service metadata and live events. The temporary server and home are removed afterward.

To inspect the native UI with demo data:

```sh
D=$(mktemp -d)
scripts/demo-home.sh "$D"
EBB_HOME="$D" EBB_SANDBOX=1 EBB_PORT=47431 dist/native/ebb.app/Contents/MacOS/EbbDesktop
```

Quit the app before removing the demo directory. The launcher rejects a home override without sandbox mode and requires an explicit port for sandbox launches.

The core transport and DTOs live in `Sources/EbbCore`, process discovery and ownership in `Sources/EbbRuntime`, and SwiftUI screens and application state in `Sources/EbbDesktop`. The native UI uses the same plan/approve/execute API and backend protections as the web client and CLI.

## Responsiveness and validation

Page loads have one owner, cancel superseded requests and check request identity before publishing. Completed scan revisions invalidate result caches. Revisited sections and up to twelve folder snapshots appear from memory. File lists are capped at 2,000 rows and lazily displayed; charts request at most 250 nodes and four levels. HTTP decoding belongs to the `EbbClient` actor. Scan progress has a separate observable model so counter events do not invalidate the workspace and charts.

Selections span folders and sections. Explorer filters, duplicate keep choices and unsaved settings have stable state owners. Button press feedback respects Reduce Motion. Dates reuse formatters. Search and assistant requests discard canceled responses; assistant requests can be canceled explicitly. Cleanup remains non-dismissable while an item is being processed.

The release suite passes 28 tests and includes deterministic delayed-response navigation tests, cache invalidation/reuse, selection persistence, isolated scan updates, draft preservation, transport, runtime ownership and chart layout checks. A 248-node fixture recorded 2.4–7.7 ms for twenty pairs of sunburst and nested treemap layout calculations on the development Mac (roughly 0.12–0.39 ms per pair across the recorded samples). This measures layout computation, not rendering or a guaranteed frame rate.

Live GUI QA uses a separately identified app with a temporary sandbox home and port. It covers navigation, chart drilling and modes, file filters, command search, path details, cross-section selection/review, duplicate keep choice, settings drafts, history comparison and approval-checkbox gating. Mutating integration tests use a fresh temporary home and exercise real Trash/undo. No real-home cleanup is part of QA.

The final GUI relaunch attempt returned `cgWindowNotFound` for both the QA app and Finder. The earlier live flows passed, but the final command-list rendering adjustment and progress-label additions were not visually rechecked after that tool failure.

The bundled IBM Plex fonts are unmodified originals from [IBM Plex](https://github.com/IBM/plex); their license is included in the app resources.

See [NATIVE-PARITY.md](NATIVE-PARITY.md) for the screen and action map. Ask Claude, background-service installation and web-origin revocation are implemented but were not executed against the user’s account or system during this UI pass. The app is an ad hoc signed local preview. Actual execution on macOS 12, distribution signing and notarization have not been verified.
