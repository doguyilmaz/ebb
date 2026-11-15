# Native Left behind workspace

Branch `feat/native-workspace`. This change integrates the previously verified helper history and absent-app review with an opt-in native owner and visible Apps workspace. Library, Updates, app removal/reset and the existing chart/cleanup features remain available.

| Before | After | Why |
| --- | --- | --- |
| Observation/review was reachable only through the private API and typed client | Apps → Left behind, plus a menu bar entry | Make the existing safety flow usable without technical API knowledge |
| Leaving Apps would otherwise stop a page-owned watch | Explicit app-owned opt-in, stop/forget and per-app forget | Explain and control its in-memory lifetime while ebb is open |
| Expanding scan/progress content could move the file list | Fixed toolbar, header, status row and review footer | Retain the file area during checks |
| A verbose checked label clipped at the narrow width | “Files checked”, reserved summary width and stable action cluster | Keep short useful status readable at 900-point workspace width |
| Technical history could become a long detail page | App identity and watch locations in bounded popovers; native grouped file outline | Preserve information without burying the primary choice |
| A metadata refresh could collide with foreground inspection/preparation | Foreground owner closes readiness and waits for the current publication | Avoid an avoidable transient helper-busy failure |
| Existing private-path aliases were rejected by Foundation-based normalization equality | Bounded lexical validation, then native root resolution | Watch valid helper locations while continuing to reject root, traversal and malformed paths |

The owner captures the exact client/nonce before admission, serializes refresh/keepalive/dismissal, coalesces native invalidations and drains reads/feed/heartbeat before replacement. Ten-minute keepalive serves a thirty-minute idle lease; it does not poll app locations. Busy scans, inspection, cleanup, reviews, pickers and package/helper work defer metadata. An external busy lease waits for an existing store/status checkpoint, with no self-triggered retry loop. Failed release blocks same-client replacement. Weak owner tests cover held start/read acknowledgements.

Earlier rows survive uncertain reads with no ready removal authority. A missing candidate is scoped history, potentially an app moved elsewhere. Every file check still uses native known-location/process checks, fresh measurement and the existing local owner proof. No data is selected initially. Only explicit selected data enters the approval review; the missing bundle is excluded. This does not establish whole-Mac absence or an atomic app-launch/reinstallation fence.

## Verification

Gated tests cover start cancellation before acknowledgement, captured-client replacement drain, read/heartbeat serialization, 10,000-event coalescing, external helper busy handling, partial reads, dismissal, release retry, omitted roots/manual mode, expiry, bounds, deallocation and inspector handoff cancellation. Layout checks exercise 900/1112-point workspaces, 569/781-point details, both appearances, long names, welcome/old-helper states and fixed native outline geometry during refresh. The native scroll view uses small overlay controls.

The real owner probe runs `RemovedAppsState` and `EbbStore` in XCTest against an owned real helper/home/port. It starts the native FSEvents feed, moves a generated fixture app into owned Trash, receives the missing candidate while the store remains on Overview, inspects current files, verifies empty initial selection, refuses execution before approval, then performs exact selected data-only Trash/Undo and explicit owner stop. No app is launched or registered and no global disk scan is created. Both processes exit before fixture cleanup. Reproduce with `scripts/native-absent-store-smoke.py` and a freshly built helper/XCTest bundle.

The first integrated probe exposed the real alias-rejection bug above. Its first diagnostic run confirmed a manual-check fallback, with no blocked readiness gate. The corrected probe passes with the same fifteen-second external event budget; no guard was weakened to accept traversal, no timeout was widened and no readiness sleep was added. An independent runtime regression opens the existing `/private/tmp` alias and verifies initial stream delivery and stop. The initial new test compile also required moving an awaited execution out of XCTest's synchronous unwrapping autoclosure.

The first final-package helper probe also refused execution with `app-inspection-changed` before any selected data was moved. The same packaged helper passed five subsequent owned probes, and a diagnostic helper passed five standalone and five bundle-contained probes, but these repetitions do not explain the initial refusal. Execution now retains the existing checks and gives distinct settings/list/identity-or-size/restriction reasons instead of the bare generic conflict. The real native probe additionally requires an initially unblocked preference review. No automatic execution retry or weakened proof was added. The original transient refusal remains an unresolved observation, not a fixed-root-cause claim.

Package identity, final counts, cleanup and live-interaction limits are recorded in the adjacent JSON evidence after verification. Offscreen renders and this real process/owner test do not prove actual menu/keyboard/trackpad behavior, frame rate, absence of every leak, reference feature parity, notarization or App Store readiness. The broader product work remains active.
