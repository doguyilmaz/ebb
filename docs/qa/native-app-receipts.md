# Recorded app context through cleanup and recovery

November 17, 2026. This advances Apps acceptance and history readability; the seven parent workstreams remain open.

## Baseline live acceptance — 0.8.128 /374

The independent Apps QA uses two signed dummy bundles and owned data under its SampleDisk. Ten original files and three background-configuration files were hash-checked. In Apps → Library, selected Harbor Studio QA, deselected all initial choices, then selected only the measured UUID container and Chrome native-host registration. Review showed exactly two targets /12 KB and explicitly retained the application. The native confirmation produced **2 done, 0 kept, 0 failed**.

Filesystem checks found exactly those two targets absent (three fixture files inside them), with the other seven original files unchanged. Removed files → Put back restored both targets individually. The UI returned to 17 files; all ten original SHA-256 hashes and all three background-configuration hashes matched. No real application, browser profile, service or user file was removed. No Trash was emptied.

This closes the previously pending live Trash/Undo journey for these two measured associations. It does not establish broader provider/browser roots, ownership of historical helper configurations, whole-app removal parity or general data-loss immunity.

## Readability issue and change

Live374 exposed a specific discontinuity: the review displayed “App container · 01234567…CDEF”, but the result/history reverted to a bare UUID and discarded the recorded app association. Optional `appContext` now survives execution, durable operation history and restore receipts. It is copied from the reviewed observation, not inferred from path names or used to authorize execution/recovery.

Review, result and history share the same container/connection naming. The history row uses its existing second line for the app and relationship; the inspector retains the full original path and exposes recorded identifier/connection in receipt details. App names and relationships are searchable alongside exact paths. Legacy receipts remain filename-based; unknown relation kinds do not acquire a container label. Restore eligibility and filesystem identity/collision guards are unchanged.

## Verification — 0.8.129 /375

Source `44f823a`; prepared `dist/native-refined/Prepared/0.8.129-375/ebb Refined.app` passes strict deep signature verification. 43 unique native test functions pass (17 XCTest, 26 Swift Testing), including legacy decoding, unknown relations, reused-cell cleanup, app-name search, restore error/connection ownership and existing history transitions. Four new light/dark context layouts include very long application names; 34 existing history states retain their native table geometry. The first new fixture render represented a disconnected store; it was corrected to use the existing ready fixture and rerun. Normal dark and long light renders were visually inspected; the normal light/dark references are retained here.

All 30 Go packages and full race suites for `internal/clean`, `internal/app` and `internal/server` pass. New owned tests check copied receipt snapshots, reopened/paged history, unchanged bytes after restore, refusal and destination-collision protection. Web typecheck and all 80 tests pass against the regenerated optional API field; the manifest/lockfile hashes are unchanged.

The packaged-helper integration passes all 12 checks. It verifies exact browser/container review, stale metadata/signature rejection, private scope, shared-data protection, Trash/byte-for-byte restore, and matching recorded app context in execution and both saved receipt types. Its temporary fixture is removed only after its helper exits. These are development fixtures, not an OS security sandbox or full security audit.

The independent native QA was updated to375, preserving its isolated environment. Its helper is byte-identical to the prepared helper; the desktop payload is identical after excluding the bundle-specific ad-hoc signatures. Live review/result/history confirms the friendly container label, recorded app and browser relationship, exact paths and expandable identifier/program. Searching “Harbor Studio” matches the two new receipts and, after recovery, their two restore receipts. Four older receipts remain without inferred context. Both targets were put back through the native UI; all ten original and three helper fixture hashes match. The full set of 23 earlier preview/app/helper fixture files also remains unchanged.

The observed result sheet fits both entries, and the existing table row height is retained. Expanded receipt details use the bounded inspector scroll region. This does not prove physical-frame pacing, every supported window size or whole-app UI acceptance. No production user data was used, and no Trash was emptied.


## Preservation and cleanup

All **101 previous comparison bundles /505 tracked files** retain their hashes. After the build, tests and packaged-helper process finished, the exact owned scratch build, Go cache, Bun cache, render directory and newly installed web `node_modules` passed owner/inode/non-symlink and no-open-file checks and were removed. **29,318 files /1,998,905,344 unique allocated bytes** were removed (deduplicated by inode; physical APFS free-space change is not asserted). The two reference renders, prepared375 package, existing QA fixtures and earlier comparison applications remain. No worktree was created.
