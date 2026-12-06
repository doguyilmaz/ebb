# Live app metadata catalogue after 0.8.34

Unshipped backend work from `5a58207` on `feat/native-workspace`, in the existing checkout. The prepared app remains **0.8.34 /280**. No GUI, API endpoint, installed helper, service or existing app bundle was changed by this stage. The current Apps removal UI still requires scan data; this is one part of removing that dependency.

## Implemented

`apps.CatalogueSource.Read` discovers application metadata independently of a disk scan. Standard roots are `/Applications`, `/System/Applications` and the user's Applications/Desktop/Downloads, with one vendor-folder level. Callers can supply explicit custom roots and chosen bundles. Sandboxed fixtures use only their fake home. Discovery never descends into an app's embedded helpers. Separate copies with the same bundle identifier remain distinct; repeated directory aliases are deduplicated by device/inode.

The catalogue deliberately has **no size fields**. An unread or unmeasured app cannot acquire a fictional zero-byte measurement. It reads the same bounded Info.plist descriptor bytes that are parsed in-process and hashed. Darwin uses the existing Foundation parser for XML and binary plists; the no-cgo/portable byte fallback supports XML dictionaries without a subprocess or temporary file. Third-party version text is preserved.

Metadata uses `os.Root` confinement, downloaded regular-file checks, no-follow/nonblocking leaf opens, and before/after file/directory identity. An internal WrappedBundle directory link is supported; outside-bundle directory links, leaf Info.plist links, FIFOs, directories and oversized metadata are rejected. This is metadata identity, **not an atomic snapshot or a checksum of an entire executable bundle**. Ancestor cloud/mount provenance still belongs to the pending inspection bridge.

`Bundle.Revalidate`, `Catalogue.Revalidate` and a compact `CatalogueProof` reject changed identity, metadata, permission stamps, bundle membership or caller-edited authority fields. Zero values and JSON-decoded UI data have no private evidence. A proof retains its owned source recipe and digest, rather than a whole app list per review. Unrelated ordinary files added between complete catalogue reads do not invalidate app membership. Directory changes during a read mark that read incomplete.

`Complete` describes **only the requested roots within these discovery limits**. It does not mean every app on the Mac was found, establish exclusive ownership of Library data or authorize deletion. Stable incomplete catalogues can be revalidated but keep an incomplete proof.

Bounds: 64 directories and 64 explicit bundles; 4 KiB/path and 1 MiB combined input paths; 1,024 enumerated directories; 32,768 entries; 8,192 app candidates; four fixed metadata workers; 1 MiB per Info.plist; 64 MiB aggregate metadata reads and 4 MiB retained metadata text; 128 reported issues. Exhaustion makes the result incomplete. Cancellation is checked between filesystem operations and before/after parsing; ordinary filesystem syscalls are not promised to be interruptible mid-call.

The existing file-based Darwin plist reader also rejects nonregular files before reading and uses a nonblocking open. A bounded subprocess regression verifies that a FIFO with no writer cannot hang that reader; the child is reaped on timeout. Existing Env/mock fallback behavior is retained for failed opens.

## Verification

- Full Go suite: **29 packages passed**; `go vet ./...` passed. Final added boundary/binary tests then passed in the focused apps/plist run.
- Focused race run: apps and plist passed on the final source/tests.
- **13 new regression functions** cover live identity, same-size/restored-mtime metadata edits, replacements, owned binary/XML parsing, private-proof/JSON boundaries, internal/outside links, FIFOs, discovery depth, duplicate copies, stable ordinary files, partial results, returned-issue/folder limits, sandbox roots and cancellation.
- No Swift/web sources or contract changed; build280's native/web checks remain prior evidence, not a fresh run. No live UI, FPS, leak, full security-audit or end-to-end uninstall claim is made here.

The warm metadata-only fixture contains 64 small application plists. Three five-iteration benchmark samples and allocation counts are in the JSON record and `/tmp/ebb-native-282-catalogue-benchmark.log`. This excludes real host discovery, app-content measurement, related-data matching, API/plan execution and UI. It is not a cold-disk or whole-app performance claim.

## UI direction retained for the next stage

| Before | After required by the connected flow | Why |
| --- | --- | --- |
| App discovery depends on a disk scan | Live catalogue plus a separate selected-app inspection | Ordinary app maintenance should not require a full disk scan |
| Missing measurement can be confused with an empty app | Explicit unknown/reading/partial size states | Avoid misleading totals and removal choices |
| App review could retain a large whole catalogue | Compact owned proof and a bounded expiring inspection | Keep review memory/lifetime explicit |
| A partial list could imply exclusive data ownership | Shared/collision checks and explicit incomplete coverage | Preserve data another app might use |

These are pending UI behaviors, not screenshots of implemented changes. The required work remains: verified per-volume/ancestor provenance; bounded expiring inspection identities with exact measured target membership; trusted plan/execution revalidation using current admission, approval, protected locations, shared-data policy, Trash receipts and undo; native chooser/drop/loading/partial/error/cancel states with retained browsing; and end-to-end fake-app removal/reset/undo plus live UI verification. The private targeted walker from [the previous stage](native-app-inspection.md) is available but not yet connected to this catalogue.

[Machine-readable verification and completed-artifact cleanup](native-app-catalogue.json).

After all owned jobs terminated, **82.86 MiB allocated** of the exclusively created race cache were removed after checking its recorded directory identity. Tests cleaned their temporary fixtures. No Swift build directory or new app package was created; normal/Prepared/Preview/private-QA apps and the installed service were preserved. No worktree was used.
