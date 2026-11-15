# Native live application workspace

Prepared **0.8.35 /281**, built from `0a6bbc0` on `feat/native-workspace` in the existing checkout. This connects the private app-inspection bridge to the native Library. Candidate packaging and exact-helper evidence are recorded in [the JSON record](native-live-app-workspace.json). The running normal **0.8.31 /277**, installed service, Preview and existing comparison candidates were preserved.

## User flow

The Library can read live metadata before any disk scan. Choosing, dropping or opening an app adds its location to the requested catalogue, then checks that app and its related files through private measured scopes. Unknown sizes remain absent/dashes; an empty measured file remains a selectable zero. App reset, cache-only selection, individual choices, Finder actions, Updates and exports remain. The **Disk scan · size inventory** source retains the previous size/Library-data ordering and scan measurements rather than inventing sizes for an unmeasured live list. Search keeps the inspected app while narrowing the list.

Inspection feedback occupies a fixed status line. Rechecking retains the same native outline nodes until the replacement result is ready, preserving the content frame and expansion state. Shared, uncertain, unreadable, offline and synced data stay visible as kept locations. Kept rows have a lock without an inactive checkbox; app rows use a separate blue icon. Long failures are limited to three lines with the complete message in scrollable details. The inspector footer remains 88 points high at the normal and additional narrow component sizes.

The main-actor inspector owns its job, known request ID, cancellation and expiry. New selections release the previous context and drain its pending start/wait before starting another. Cancellation can be sent before a lost start acknowledgement returns. Retired responses cannot replace the current selection. Connection shutdown drains owned work; a weak-reference fixture checks that an outstanding request does not keep the inspector alive. Edited choices are retained in a bounded 32-app session history. Expired/changed contexts require a recheck, and selected paths are still explicitly reviewed before Trash operations.

Live JSON exports retain the observation's creation/expiry and related locations; CSV leaves unknown measurements blank and retains formula escaping. The previous disk-scan export remains available. Metadata catalogue completeness covers its requested locations, not every possible application on a Mac. Wider entitlement/group-container ownership and vendor coverage remain open.

## Native process and Apple policy

App removal/reset now checks the selected bundle's resolved directory identity and native executable paths, including alias ancestors, instead of treating every unrelated `Electron` as that app. Planning shares one process snapshot; execution checks again before each action. Data precedes the bundle, so its identity remains available throughout the reviewed operation. Generic non-app cleanup rules and the established portable CLI process guard are preserved.

The native reader covers the **current account**. It uses libproc metadata, not arguments, environment, executable contents or process-memory contents. If an updater has moved/unlinked an image, bounded executable-mapping metadata supplies file locations. An unreadable live image remains a refusal; a bounded kqueue exec/exit subscription and recheck handles process transitions without treating a timeout as absence. Descriptors are closed and marked close-on-exec. This is not an atomic launch/filesystem transaction or a guarantee about another account's protected processes.

Downloaded Apple bundles can be reviewed separately from physically macOS-protected bundles. Apple-related data still stays kept: a `com.apple` identifier alone is not publisher or exclusive ownership proof. Old serialized Apple app records retain their prior conservative policy. Signature/entitlement-based Apple-data ownership is separate future work.

Private inspection progress/path data is no longer placed on the shared event stream. A new owned HTTP regression failed on the initial implementation with a **547-byte** inspection payload, then passed with an identity-free completion marker. Job details remain behind the local-owner endpoint. This is a focused regression of the new unshipped bridge, not evidence of an incident in an installed release or a fresh whole-codebase security audit.

## Verification and limits

The full Swift suite passed **533 tests** (320 XCTest +213 Swift Testing). Nine focused inspector/source/lifetime/export/layout cases also passed with nanosecond-format expiry input. Fourteen nonvisible AppKit/SwiftUI component renders cover light/dark, normal/narrow widths, ready/refreshing and long-error states. Manual inspection sampled workspace/narrow/error output and found the inactive kept checkbox, ambiguous app icon and unbounded error text; the retained final images are a subset, not a claim that every screen was manually reviewed. [Workspace render](native-live-app-workspace-light.png), [long-error render](native-live-app-error-dark.png). These are non-key component hosts; active-window tint, native menus, real chooser/drop delivery, trackpad/FPS and whole-app leak profiling are not claimed.

The final backend passed all **29 tested Go packages**, `go vet ./...` and a **five-package race run**. Owned executable fixtures distinguish identical names, exercise a mapped-but-unlinked image, copied path-buffer values and kernel exit notification. Process fixtures passed three focused repetitions and the CLI app scenario passed five. An earlier full-suite CLI invocation refused an unresolved process image; the original transient PID was not established, so no more specific host root cause is asserted. Bounded transition handling remains fail-closed. Web generated types passed **80 tests /274 assertions**, typecheck and a production bundle build. Thirteen package-publication regression tests passed.

An isolated current-account process-snapshot benchmark uses three single-iteration samples on this M2 Pro. Median Go allocation was approximately **11.76 MB before /0.59 MB after** reusing private native output buffers. The observed timing samples overlap; no whole-application speedup, peak RSS, leak or disk-scan claim follows from them. Exact values and scope are retained in the JSON record.

| Before | After | Why |
| --- | --- | --- |
| App intake requires a saved disk scan | Live metadata and app-specific checks | Review one app without a whole-disk prerequisite |
| New live rows could masquerade as zero-sized scanned apps | Separate live/scanned entry types | Preserve unknown versus measured values |
| Rechecking can replace the file area with progress content | Fixed status line and retained native rows | Keep the inspector stationary |
| Kept locations show inactive selection boxes | Lock and visible keep explanation | Avoid suggesting an unavailable action |
| Very long failure text can dominate the pane | Three-line message and full scrollable details | Keep the recovery action and footer readable |
| A late disk-source read can replace a newer Library choice | Source/connection ownership guards | Preserve the user's current selection |
| Any matching executable name can block an app | Selected-bundle native identity checks | Unrelated common executable names stay unrelated |
| Private check details enter the shared stream | Empty completion marker; local-only detail reads | Keep the new inspection boundary consistent |

All four exact-helper probes passed: the Swift native integration suite (including real expiry/report decoding and no-scan reset/undo), direct app removal/reset/changed-data refusal/undo, engine handoff, and service review. The separate closed QA copy was updated while preserving its identity/environment and installer; source, QA and normal bundles passed strict deep signature verification. The normal target fingerprint and observed PID `94172` were retained. The live CUA attempt failed with `Sky Computer Use native pipe startup failed`; the QA app remains unlaunched, and no live GUI/FPS validation is claimed.

No real application or user data was removed, no host Homebrew operation ran, and no existing app/service was restarted. After all owned jobs terminated, directory identities were checked and the completed race caches, Swift build and temporary renders were removed. Across this bridge/workspace session, approximately **1.32 GiB of allocated owned artifacts** were removed (including the prior bridge cache); the exact block counts and observed free-space readings are in the JSON. Required Prepared/normal/Preview/private-QA apps and the installer were retained. No global cache or worktree was removed. Broader parity, live UI verification and the remaining maintenance/update features stay on [the coverage roadmap](../NATIVE-COVERAGE.md).
