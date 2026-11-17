# Per-app recent-document history — source checkpoint

November 17, 2026, based on `b7b1ebe`. This is **not a verified native release**. The latest prepared comparison stays **0.8.146 /392**. All seven parent workstreams remain open.

## Implemented in source

The selected-app discovery now checks only immediate `.sfl2`, `.sfl3` and `.sfl4` files under the configured home's `Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments`. The filename must match the complete selected bundle identifier, ignoring case. App-name guesses, identifier prefixes, embedded-helper identifiers, global lists, the containing directory and unknown formats are excluded. No shared-file-list archive or referenced document is opened by this adapter.

The adapter reuses bounded directory traversal, discovery/result limits, cancellation, catalogue sharing and the existing private review/measurement lifecycle. Matching directories, links and multiply linked files are rejected with an incomplete-check issue. Duplicate installed app identities and incomplete catalogues retain their existing protection. Absent-app observations are historical and kept. This adds no general disk-scan/orphan rule.

Native source separates these records into **Personal history**, with readable list labels and exact paths still available. Initial selections, ordinary app/data shortcuts and cache shortcuts exclude history. A separate explicit history shortcut and individual selection remain available when the backend permits review. The explanation distinguishes saved shortcuts from documents and warns that the app or macOS can recreate the list. Review details explain the effect; recorded results/history retain the typed relationship. Files and Kept share the same presentation model.

This advances the per-app history gap in the [discovery contract](../NATIVE-APP-DISCOVERY.md). The pinned [Mole source, lines 1667–1684](https://github.com/tw93/Mole/blob/ee7be609c70a568d7bc386b1442963f47c6a33ed/lib/core/app_protection.sh#L1667) was reread for its exact path/format scope. No reference implementation was executed or copied into ebb. Embedded identities, helper plists and the other reference gaps remain separate work.

## Evidence and limitations

Five focused Linux functions pass normally and with `-race`: three new discovery/matching functions and two existing operation-context functions, now including the new relation. Fixtures cover supported formats, prefix/sibling/global-list rejection, duplicate identities, incomplete catalogues, symlinks, hard links and directories. The operation-context test verifies receipt persistence, exact fixture-byte restoration and refusal to overwrite a newer file. That test exercises the generic operation pipeline; it is **not** an integrated recent-history discovery → native review → Trash/Undo acceptance test.

The complete `internal/apps` and `internal/clean` race run did **not** pass on Linux. A disposable snapshot of baseline `b7b1ebe` produced the same 13 top-level failures. They include unavailable native container provenance, existing app-inventory assumptions, Unicode normalization and sandbox-path fixtures reaching the scan-device guard. The apps run stops at an existing container test panic, so the full run provides no complete suite coverage or blanket no-regression claim. Exact failure names are retained in [the record](native-personal-history.json). No production safeguard was relaxed to make the Linux run pass.

The local macOS isolation attempt stopped before target execution because setting its memory limit failed. Its unused 2 GiB sparse volume was detached and its 10,489,856 allocated bytes removed. Tests instead ran in the already-installed Linux/arm64 Go image with no network, read-only sources/modules/root filesystem, an empty environment, a non-root dummy user, dropped capabilities and bounded CPU/memory/process/file/disk/time. Scratch and baseline copies disappeared with each owned container. The initial container had a non-executable scratch mount; the next exposed the product's intentional root refusal. Those harness settings were corrected, without changing production behavior.

## Required next gates

- Compile the native changes; run `AppPersonalHistoryTests`, existing app initial-selection/evidence/kept/review tests and affected layout/lifetime checks.
- Run the new Darwin exact-file inspection/revalidation regression and existing affected native engine suites in a suitable controlled macOS environment.
- Verify native Files/Kept grouping, selection shortcuts, effect disclosure, review, saved result and exact Trash/Undo on owned recent-history fixtures. Keep actual document bytes and unrelated lists unchanged.
- Check readable rows, both appearances, narrow/wide bounds, expansion/filter/keyboard state and no page shift. No rendered or live native acceptance is claimed here.
- Only then prepare a new comparison app; retain392 and earlier bundles.

The security-audit guidance used for the source review requires enforced execution bounds; it does not turn these checks into a full security audit. Native execution remains unverified, not implicitly covered by the Linux fixtures.
