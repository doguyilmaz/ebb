# Native independent-folder duplicate workspace

Source: **fb37556**. This checkpoint implements the native client/workspace for the existing private folder search and review protocol. It is **not a new packaged release or a live GUI verification**. Prepared **0.8.86 /332** and all existing comparison applications remain unchanged.

## Behavior

- A local folder can be chosen before any saved disk scan. The older disk-scan path remains available, with explicit capability checks for independent search and removal.
- Discovery and content-comparison progress occupy the existing status row. The workspace status links back to an active folder search when another page is open.
- A private result belongs to its request ID, folder, reference, minimum-size policy and expiry. Shared disk-search events and refreshes cannot replace it; the generic heartbeat does not poll the old search endpoint merely because a private search is active.
- Renewing a search keeps its previous comparison visible. Removal becomes unavailable immediately, and remains unavailable after cancellation or expiry. Changed-file responses revoke the corresponding result; they never fall back to a generic path-based plan.
- Review sends the owned result ID, presented result time and retained copy paths. The engine derives removal targets. A private plan returned after its connection or result retires is discarded using the captured client.
- Connection replacement and shutdown cancel owned work. No real user-file cleanup was executed for this checkpoint.

## Reproduced and corrected

The first runnable regression suite failed two tests:

1. While the first search's DELETE was held and configured to fail, two successive replacements lost the old job's owner and started another search. The controller now replaces its active job only when the new POST is actually about to begin, after retirement and the previous worker have settled.
2. Invalidating a previous review during a new search replaced the running phase with the retained old result's expired phase. Invalidation now applies only to the current completed result.

Both assertions passed unchanged after the source corrections. Tests also cover delayed start acknowledgements, cancellation before a POST, single-job cancellation coalescing, retained comparison without removal authority, connection replacement, controller deallocation during a held request, owner/path/verification/threshold/expiry validation, no-scan entry, shared-event isolation and late private-plan discard.

## Verification

- Full Swift package: **604 XCTest passes, two optional skips, zero failures; 235 Swift Testing passes in 60 suites**. Total: **839 passed**, two skipped.
- The skips are the optional authored signed universal application fixture and the separate owned-helper removed-app integration flow. Neither is counted as a pass.
- Focused duplicate/client/store/preview/reference/metadata regressions: **49 passed**.
- New native layout tests: **two passed**, exercising light/dark appearances, 1112/1292-point workspaces and a 704-point height. Long folder names retain visible controls; ready/rechecking/expired comparisons retain the same outline frame. The no-scan entry has no outer scroll view.
- Rendered fixtures were inspected. They intentionally have no real file stamps or actual PDF contents; their preview placeholders are not evidence of live PDF loading. Existing guarded preview/reference tests are separate checks.
- SHA-256 preservation check: all **295 application-bundle files** from the pre-cleanup manifest remain unchanged. Unrelated untracked work is untouched.
- Commands, source/log fingerprints and counts are in [the evidence record](native-independent-folder-workspace.json).

Representative native fixture renders: [long-folder recheck](native-independent-folder-checking-light.png), [no-scan entry](native-independent-folder-empty-dark.png). These show component geometry, not a new signed application or physical animation performance.

## Remaining work

Package an isolated candidate and exercise the real helper through native folder selection, discovery/content progress, cancellation, PNG/PDF comparison, review, fixture-only Trash and byte-for-byte Undo. Preserve the prior candidates. Check physical input, accessibility and screen transitions before calling this flow delivered.

The app-inspection controller uses a similar queued-job assignment pattern; its rapid-replacement/failing-cancellation behavior should receive its own deterministic reproduction rather than being assumed covered by these duplicate tests.

The full product redesign remains open. This checkpoint does not establish premium branding, feature parity with reference applications, perceptual similarity, files below the private inventory's 1 MiB threshold, references outside the selected folder, cloud/external-location policy, whole-app memory safety or physical frame-rate performance.
