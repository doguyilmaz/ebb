# Native file and folder details — 0.8.13 /259

Scope: the native macOS detail sheet, its request ownership, folder ages, and cleanup selection. The Go engine, web UI, scan behavior, and cleanup execution policy are unchanged in this wave.

| Before | After | Why |
| --- | --- | --- |
| File and folder details used the same 720 × 650 sheet with actions mixed into scrolling content and every finding expanded. | A fixed detail panel separates its header, scrolling information, and persistent Finder/browse/cleanup actions. Findings expand individually. | Keep the next action reachable while allowing a readable amount of information at a time. |
| The raw path appeared before the size, and the API's largest-item list was not shown. | Size and modification information lead; Location expands to the selectable full path. Folder details also expose Largest items. | Give ordinary users a useful first view while preserving information for detailed inspection. |
| A vertically stacked prototype left the last three age buckets below the fold. | Folder metadata and the six-bucket age chart sit side by side, with a findings count in the header. | Show the whole age comparison at once and signal additional findings below it. |
| An age request could fail after the file details loaded, leaving the error invisible. | File ages have their own failure state and retry. The loaded file details remain available. | A graph failure should be understandable and recoverable without reloading unrelated content. |
| Loading reserved graph space but empty/error states collapsed it. | Graph loading, empty, loaded and ordinary failure states retain the same minimum height. | Keep findings and notes below the graph from shifting during a retry. |
| A missing client left the detail sheet showing progress indefinitely; the request key used only the path. | Disconnection has an explicit state, and reconnecting with a new client changes the request key. | Make connection state honest and allow the same path to load after reconnection. |
| Only the explanation response checked cancellation; old age responses had no independent ownership check. | Detail and age requests each carry an identity, invalidated by navigation or dismissal. | Prevent a delayed response from replacing the next folder's information. |
| The prototype reset only the panel's identity while keeping its state owner outside that identity. | The presenter keys the entire detail view, including its state owner, to the selected path. | Keep each item's notes, disclosures and cancellation owner scoped to that item. This is a lifecycle design choice; a live transition failure was not reproduced. |
| Save note could remain enabled without a connection. | Saving is disabled while disconnected. Existing notes and optional metadata assistance remain available in the detail flow. | Avoid an enabled action that silently does nothing. |

## Verification

The final release Swift suite passed **187 XCTest cases + 12 Swift Testing functions**. This includes seven detail-request lifecycle tests and two layout tests. The new layout checks cover fourteen light/dark state renders at 740 × 560 points and equal 293-point minimum graph space through loading, empty and failure states.

The request fixtures exercise delayed explanation/age responses after navigation, age-only failure/retry without reloading details, disconnection/reconnection identity, dismissal invalidation, request cancellation followed by reuse, and avoiding age requests for files. Cancellation and deliberately uncancelled late-response cases are separate checks.

The exact final 0.8.13 /259 packaged helper passed the native integration and engine handoff flows, including details/notes, approval refusal, Trash, receipts, app-data-only cleanup, duplicates and undo. Strict candidate and closed private QA-copy signature checks passed. Helper SHA-256: `cd85c17eabb678982e24e5acfc712e234619dea6a5cc2469666228f8bc6c899c`. The original private QA installer was hash-verified unchanged. The existing test-only `weak variable ... was never mutated` warning in NativeTableInteractionTests remains; it is unrelated to this change.

Owned Swift build intermediates were removed after all build/test/smoke jobs ended. The allocated size removed, exact test counts, logs and pending GUI gate are in [the evidence record](native-path-details.json). No worktree was created; comparison packages and user directories were preserved. No Go or web source changed, so their broad suites were not repeated in this wave.

Native component render tests cover file, long Unicode filename, extreme allocated size with unknown modification date, folder ages/findings, age failure, loading, detail failure, and disconnection in light and dark appearances. Representative renders: [file](native-path-details-file-light.png), [folder light](native-path-details-folder-light.png), [folder dark](native-path-details-folder-dark.png), [long filename and note](native-path-details-long-file-light.png), [age failure](native-path-details-age-error-light.png). These use AppKit-hosted SwiftUI views without driving a live application window; they do not establish frame rate, scrolling feel, sheet presentation behavior, or end-to-end keyboard operation. The native render window is inactive, so button accent appearance also needs the live check.

Live macOS GUI verification is **pending**. The native automation inventory failed before opening an app with `Sky Computer Use native pipe startup failed`; browser inventory also reported `The browser access host is unavailable`. No claim of successful live interaction is made for this wave.

Required live follow-up when the host is available: open file and folder details from Browse and charts; expand Location, findings, Largest items and assistance; edit/save/reopen notes; add/remove cleanup choices without executing cleanup; scroll while keeping footer actions reachable; test Escape, reconnect, rapid folder changes, and both appearances. Check that expanded content and scrollbars remain within their content pane.
