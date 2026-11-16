# Duplicate folder-selection policy

Source `c6ca14b976187d77c3fc11154f4769543b719ab9`. This correction is included in prepared **0.8.86 /332**, packaged from `b7a69be`. Candidate 0.8.85 /331 remains available; its earlier native copy-layout/selection live QA is still pending.

## Reproduction

The existing broad duplicate search skips application packages, libraries, hidden folders and dependency directories. Its walk deliberately exempted the chosen search root, and it did not check ancestors above that root. Selecting `Library`, `Library/Caches`, a package interior, `.cache` or `node_modules` therefore let the same files enter exact-duplicate groups. Scanning an inner folder as its own disk-scan root also lost the excluded ancestor.

A fixture-only reproduction failed 25 assertions across five directory kinds before the correction. Each case first confirmed that the broad search omitted the files, then demonstrated an incorrect group from direct-folder, nested-folder, reference-file and independently scanned-inner-folder requests. No actual cleanup was executed in this reproduction. This is a same-user data-protection/classification defect, not a claimed remote or cross-user vulnerability.

## Correction

- A shared location policy checks the chosen directory and every path component, including components above the disk-scan root. A narrower search cannot reclassify excluded app-owned files as personal duplicate candidates.
- The asynchronous facade validates before starting work; the synchronous engine validates too. File IDs and invalid root IDs are rejected as search folders. API callers receive HTTP 400 with `invalid-duplicate-scope` and an actionable explanation.
- The policy and broad directory walk agree on case-insensitive library/dependency names, consistent with the existing case-insensitive package extensions. Normal personal folders and similar-but-distinct names remain searchable.
- Duplicate review checks each recorded copy's parent location as well. Current file stamps from an older saved result do not make an excluded app-owned file an appropriate duplicate-removal candidate.
- Existing keeper/target stamp checks, exact-group selection, approval, Trash/undo and general explicit file/app cleanup flows remain in place. The new check is a name policy, not a replacement for filesystem identity, symlink, mount or concurrent-writer checks.

## Verification

`go test -p 2 -json ./internal/dupes ./internal/clean ./internal/app ./internal/server` passed all four packages: 290 top-level tests, 412 passes including subtests, zero failures. One optional `TestNativeAPIComparison` skipped because `EBB_NATIVE_BENCH_ROOT` was not set. The dedicated reproduction and new review/API checks also passed before the broader run.

Coverage includes eight excluded-directory spellings, immediate/nested/above-scan-root selection, reference-file searches, ordinary-folder and filename controls, previous-result preservation, released work admission after rejection, and simulated prior-version results with current stamps. Existing content verification, changed-keeper/target refusal, exact review selection and fixture Trash/undo tests passed in the full related packages. `git diff --check` passed. No real-user removal or service-control operation was performed.

There is no new native UI source in this correction. Candidate331's 41 focused native passes remain scoped to that source; packaged live testing is still pending after CUA failed for QA and Finder. This correction does not implement arbitrary unscanned-location search, cloud/external-drive support, perceptual similarity or semantic PDF comparison. Those remain explicit requirements of the broader goal. Standalone duplicate search needs its own bounded inventory/result lifecycle and review authority rather than silently replacing the saved disk scan.

## Packaged verification

`dist/native-refined/Prepared/0.8.86-332/ebb Refined.app` built successfully (native release build 69.50 seconds) and passed strict/deep signing checks. All 350 prior distribution files and all seven existing QA fixture files remain byte-identical. The running isolated QA331 bundle was not updated because native capture still returned `cgWindowNotFound` for both QA and Finder.

An isolated helper check used the actual 331 packaged engine to scan six authored files and reproduce the inappropriate Library duplicate group. The 332 packaged CLI refused that scope without replacing the saved result. Restarting the 332 server with that real 331 result rejected its removal review with HTTP 409 (`duplicates-changed`). Eight folder/reference requests returned HTTP 400 (`invalid-duplicate-scope`) without starting work or changing the saved result. An ordinary Documents search then produced the correct group; review contained exactly the unkept copy, required approval, and was discarded. No approval/execution was sent. All six authored files retained their SHA-256 hashes; the owned helper exited before its temporary fixture was removed.

The initial smoke harness incorrectly expected HTTP 200 for discard. Existing route/tests establish HTTP 204. Correcting that assertion (and additionally requiring a subsequent GET to return 404) made the complete rerun pass; no product-source change was made. [Packaged evidence](native-duplicate-scope-release.json) records executable hashes and these limits. This is helper/API integration evidence, **not** a native visual/interaction pass. The full UI/redesign, arbitrary-location/similarity, reference parity, optional storage-source and performance/leak requirements remain open.

Cleanup removed 326,463,488 allocated bytes from the completed release scratch, reinstallable web dependencies and generated web assets. All 2,646 retained workspace files were hash-checked unchanged across cleanup, including every comparison app and source file. Existing pending live-QA fixtures/renders remain available.
