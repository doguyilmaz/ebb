# Home-path consistency in saved views

November 16, 2026. Extends the verified home-relative detection correction to read projections. This is not a new app-removal authority or a claim of complete reference parity.

## Reproduced problem

An owned home has an alias spelling in the service environment and a canonical spelling in the native selected scan. Before this fix, the canonical scan lost a nested user-installed app, related-file associations, personal-file attribution and package/cache entries that the alias scan retained. The failing regression is recorded in `/tmp/ebb-home-projections-before.log`.

The running build348 QA helper reproduced the same class of problem: 14 fixture applications, zero related-file bytes/paths, zero package projects/packages/cache entries and no personal-files category. This was a read-only observation of the existing owned SampleDisk; no removal was performed.

## Change and boundary

Apps, Sources and Packages now use the same validated home spelling as scan analysis. The mapping must belong to the scanned tree. The configured home, catalog observations, bound scan identity, user protections and removal guards are unchanged. Apps retain scanned target paths and shared-container classification.

The original and resolved home identities are checked before and after each projection. Packages also checks before returning a cached result and keys the cache by scan ID plus effective home spelling. A home retarget during package analysis rejects the answer before it can enter the cache. Existing cleanup invalidation remains in force. These are point-in-time checks, not a filesystem transaction or proof of exclusive file ownership.

## Regression coverage

- Alias and canonical full scans: nested app bundle, related cache, shared group container, Documents attribution, project package/version and Bun cache survive.
- Retarget the owned home alias during package analysis: reject the result; restoring the home allows a fresh result; the following unchanged call uses that valid cache.
- Existing cleanup-during-package-read regression still passes.
- Full app/apps/sources race suites pass (`/tmp/ebb-home-projections-suites.log`).

The first all-package run failed `TestScanAgainListsOnlyWhatChanged` because the native journal path fell back to a full scan. Three isolated repeats passed. This test contains a fixed 1.5-second delivery wait; no assertion was weakened and no production delay was added. The failure remains recorded in `/tmp/ebb-home-projections-all.log`, with repeat evidence in `/tmp/ebb-projections-fsevents-repeat.log`. Final full-suite and packaged verification are recorded below when complete.

## Disk maintenance

The first full-suite launch could not create a log because the volume was full. Removed 5,841 regular Go archive cache files older than 24 hours that contained both this repository’s exact source path and ebb internal package identifiers. No Go compiler/linker was running and lsof found no open files in the cache; file/root identities were rechecked before removal. Allocated bytes released: 4,577,128,448. Shared/unidentified/recent cache entries, source, fixtures and all comparison applications were retained. No Swift scratch tree was created.

The subsequent shared-cache retry failed before tests: standard-library cache entries disappeared while the shared cache shrank from gigabytes to 6.6 MB and volume free space rose to 39 GiB. The cleanup performed here only removed old project archives, not standard-library entries; a concurrent external cache change was observed. Toolchain source directories remain present. Final validation uses an owned isolated cache to avoid the shared-cache dependency.

## Completed source verification

Source commit: `784f77a`. The isolated-cache `go test ./...` run exited 0: 30 packages passed, four packages have no tests (`/tmp/ebb-home-projections-all-isolated.log`). The earlier native-journal timing failure remains visible above; a passing retry does not establish that its scheduling sensitivity is resolved. Production timing and existing test assertions are unchanged.

## Packaged and live verification

Prepared **0.8.103 /349**, source `784f77a`, under `dist/native-refined/Prepared/0.8.103-349/ebb Refined.app`. The Go helper was rebuilt; unchanged Swift code reuses the verified build347 executable carried by348, then is resigned in349. Strict app/helper signatures pass. No Swift scratch tree was needed. All 75 prior comparison bundles and their exact 375-file sets/hashes remain unchanged.

The packaged bound-source smoke passes capture, catalog observation, identity-bound scan/rescan, home-relative findings, root-replacement rejection and previous-result/fixture preservation. Its helper exited and owned scratch was removed.

The QA bundle was updated only after native Quit and closed-process verification. Environment values were preserved without logging credentials. The existing saved canonical SampleDisk result was reused; **no new scan was needed**:

| Read projection | Build348 | Build349 |
| --- | ---: | ---: |
| Apps | 14 | 14 |
| Related app paths | 0 | 245 |
| Related app bytes | 0 | 15,712,256 |
| Package projects | 0 | 1 |
| Project packages | 0 | 1 |
| Bun cache entries | 0 | 2 |
| Personal-files category present | No | Yes |

Native UI verification: Apps → Disk scan shows related files while retaining the kept/shared treatment; only the eligible bundle starts selected. Insights → Space flows restores home-relative labels and personal attribution. Packages shows one project, 57.7 MB dependencies and 15.7 MB Bun cache, with the project location visible. These observations do not establish all-size layout or frame-time acceptance. The six existing PNG/PDF fixture hashes are unchanged; no removal/review confirmation was executed.

The owned isolated Go cache was removed after all build/test processes exited, lsof reported no open files and its directory identity was rechecked. Package stage also removed. Machine-readable evidence: [build349](native-build-349.json).
