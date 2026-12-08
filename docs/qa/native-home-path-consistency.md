# Home-relative findings across native source selection

November 16, 2026. Source `604e175`; prepared `0.8.102 /348`. Advances correctness in workstreams 2 and 6; the seven parent workstreams remain open/partial.

## Confirmed problem and change

The owned QA service was configured with `/tmp/.../SampleDisk`, while NSOpenPanel supplied `/private/tmp/.../SampleDisk`. Native bound scanning correctly recorded the canonical root, but home-relative detectors expanded `~` using the other spelling and missed the tree. The same fixture consequently showed zero cleanup findings. A native integration test reproduced the loss before the fix (`/tmp/ebb-home-alias-before.log`).

Analysis now reconciles only the configured home with the tree's path representation. It preserves already-matching paths, considers the resolved home only when it lies in/contains the scanned tree, and validates the original/resolved directory identities before and after detection. Only that analysis receives the adjusted environment. The application environment, source catalog, bound-scan constraint and removal guards are unchanged. Findings retain the actual scanned target paths. Literal absolute rule paths remain literal.

If the alias is retargeted or the directory is replaced during analysis, the new findings are rejected. A scan does not overwrite the previous result; a post-restore refresh reports the refresh failure instead of publishing those findings. This is point-in-time detection evidence, not a filesystem transaction or removal authorization.

## Verification

- Four new native-filesystem test functions cover alias/full canonical/bound/subfolder scans, retained user protect rules, unchanged application environment, unrelated sibling rejection and directory replacement. The retarget test exercises both full scanning and post-restore refresh through a fake tool callback; no simulator or external tool is run. Previous `last.json`, `last.tree` and snapshot index bytes remain unchanged on rejection.
- Full affected suites (`app`, `detect`, `clean`, `storage`) passed with the race detector: `/tmp/ebb-home-mapping-suites-final.log`. The first broad run caught a fixture representation error: its synthetic tree omitted the normal macOS firmlink mapping; correcting that test setup did not change production code.
- `go test ./...` passed: 30 tested packages plus four without tests, `/tmp/ebb-home-mapping-all.log`.
- The packaged-helper smoke test now starts its owned sandbox through a home alias, checks a home-relative fixture finding through canonical bound scan/rescan, and retains the existing selection observation/root replacement/previous-result/fixture-byte checks. It passed against348: `/tmp/ebb-348-bound-smoke.log`. Its owned helper exited and fixture was removed.
- Live QA348: a full rescan of only the existing SampleDisk restored **113.3 MB /11 findings** across seven cleanup categories. The saved native `mac1` root identity remains present; all finding targets are within the canonical owned root. Six existing PNG/PDF fixtures retain their hashes. No cleanup/removal was executed.

## Package and remaining scope

The native Swift sources, packaging template and icon are unchanged from347. To avoid another large scratch build,348 reuses that verified desktop executable, rebuilds the Go helper, updates the three-part marketing version/integer build and resigns/verifies the prepared app. The normal installed target is unchanged. All74 prior comparison apps/370 files retain their file sets and hashes. The temporary package stage was removed; no Swift scratch directory was created. See [package evidence](native-build-348.json).

Other consumers of home spelling still need their own audit: Apps saved-inventory relations, source attribution and package views use the original environment. This change does not claim those projections are corrected, nor that arbitrary absolute aliases or real provider/offline paths are supported. Their evidence/authorization boundaries must remain intact.

## Duplicate paint control

Using accepted Swift code in347, the main window showed active colored chrome before and after a broad → reference search. Its first post-action capture still omitted some right-side content; the reverse capture was complete. Inactive-window state therefore is not a sufficient explanation. No new paint workaround was accepted. Capture timing alone does not prove physical first-frame timing or global frame-rate behavior; the issue remains open in the backlog.
