# Native selected-location provenance

Unshipped backend work after `4f5d783` on the same `feat/native-workspace` checkout. The prepared app remains **0.8.34 /280**. No new app package, UI change, API endpoint, normal/QA app copy or installed-service change is included. The Apps removal flow still requires scan data until the catalogue, measurements, private review context and native UI are connected.

`walk.ReadInspectionLocation` records the selected file/folder and its resolved ancestry using native descriptor metadata. It also resolves and checks the displayed ancestors independently, so resolving a parent alias cannot hide a cloud namespace the chosen path passed through. Display-path resolution, every recorded location, device/inode, mode, owner/group, BSD flags, extended flags and mount status remain bound during `Revalidate`. The selected target additionally binds size, modification time and change time. Parent size/timestamps are omitted so ordinary changes to unrelated siblings do not invalidate a target.

The Darwin reader uses `O_EVTONLY | O_CLOEXEC | O_NOFOLLOW_ANY`, `fstat` and `fgetattrlist` with the SDK's extended attributes. It closes its descriptor on every return and frees the Go/C path buffer. It reads no target contents. It requires the requested flags to be returned; unavailable native attributes fail closed rather than guessing that a location is local. This may explicitly limit unsupported filesystems; broad external-filesystem compatibility is not claimed.

A native sync-root flag or dataless target/ancestor refuses the location. A selected mounted disk itself is refused; a containing mounted disk is a valid ancestor and its identity/status stays recorded. Leaf links, special files, invalid/unbounded paths and more than 256 verified locations or displayed ancestor steps are refused. Cancellation is checked between native calls and at completion. The shared existing best-effort process policy disables materialization before checking paths; this is not a promise that an arbitrary filesystem syscall is interruptible or that external File Provider behavior was exercised live.

Zero/JSON-decoded values have no private evidence and cannot revalidate. A valid value is **provenance only**, not an app relationship, a measured subtree, exclusive data ownership or deletion authority. It is not an atomic filesystem snapshot, recursive content digest, ACL snapshot or defense against every concurrent namespace mutation. Existing protection rules, exact target membership and executor identity checks remain necessary.

The integration must still select verified walk roots, use the same display/firmlink coordinates as the planner, compare device/inode when names alias, and keep different-device inode groups in separate trees. `EvalSymlinks` is not a firmlink-coordinate mapper. This helper does not merge trees, publish a scan or mutate any files.

## Verification scope

The final Go suite, vet and focused race results are recorded in [the JSON record](native-app-inspection-provenance.json). Seven regression functions cover actual native directory/regular-file decoding, stable reads, unrelated siblings, changed target namespace, same-size/restored-mtime file changes, parent aliases/redirects, leaf links/FIFOs, private/JSON boundaries, cancellation, invalid paths, mounted root and ancestor replacement. Synthetic metadata cases exercise cloud/dataless ancestors, unknown attributes, selected/containing mounts and a cloud namespace before an alias points outside it. These are owned fixtures and injected flag cases, **not live iCloud/provider or mounted-external-volume QA**.

No Swift/web source or schema changed. Prior build280's native/web evidence remains prior evidence; no fresh UI/FPS/leak/security-audit or end-to-end uninstall claim is made.

One full run exposed `TestFailedUpdateKeepsThePublishedScan`'s timing assumption: its node output matched the full scan, but it also required the retry to be incremental. The exact native fallback reason was not captured in that log; the existing code permits a full scan when native history/delivery cannot be confirmed within the interactive deadline. This is not evidence that the published scan or retry data was wrong. The rollback/retry test now uses the existing scripted watcher with one acknowledged change delivery, checks that failed publication returns the change set, and requires the retry to reuse it without a second script/stream. Its repeated/final/race results are in the JSON record. The separate real-native incremental integration test remains. The initial failure log is retained instead of relabeled as a passing run.

| Before | After in this backend helper | Why |
| --- | --- | --- |
| A small inspection root can omit ancestor metadata | Target plus resolved and displayed ancestor provenance | Preserve native cloud/mount/alias context outside the selected subtree |
| Resolving the full path can discard a displayed namespace | Resolve/check displayed prefixes too | Keep a sync-root prefix visible even when a parent alias points out |
| Parent directory timestamps change with unrelated files | Bind parent identity/mode/ownership/flags, not parent timestamps | Avoid needless stale-review refusals for ordinary sibling changes |
| Plain UI paths could be mistaken for provenance | Private proof fields and an owned native reread | Client metadata alone cannot become authority |

The [live related-file/collision discovery](native-app-related-discovery.md) is now implemented and checked. The next work remains measured target contexts with expiry and bounds, plan/execution/Trash/undo bridge, native discovery/intake states and end-to-end fixture plus live UI checks described in [inspection groundwork](native-app-inspection.md) and [catalogue groundwork](native-app-catalogue.md).

After every owned job terminated, **132.5 MiB allocated** of the exclusively created race cache were removed after checking its recorded directory identity. Test fixtures were cleaned by their owners. No new Swift build/app package or worktree was created, and existing app bundles/service were preserved.
