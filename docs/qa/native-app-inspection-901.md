# Memory and CPU during app file inspection

Build 0.8.655 (901) reuses temporary macOS directory buffers when inspecting selected paths. Each live read has exclusive buffers, including nested calls. At most one small set and two full sets stay idle between inspections. Directory entries are still requested from the current descriptor. App identities, linked locations, group data and Trash eligibility still go through their existing checks.

The initial allocation profile of the absent-app fixture attributed 86.1% of allocated bytes to directory scratch storage. A first experiment with per-processor pools raised median peak physical footprint to 20.0 MiB. The shipped variant bounds idle storage across processors. It also checks the identifier prefix before testing subdomain eligibility, avoiding a separator count and string construction for unrelated installed apps.

## Generated file inspections

On an Apple M2 Pro, six alternating pairs of fresh benchmark processes ran 300 complete inspections apiece. Each historical-app inspection verifies absence, discovers a preference and a cache with 128 files, measures them and reviews that exact selection. Registration and running-process providers are fixture inputs. CPU and process peaks cover all 300 iterations, fixture setup and teardown. The table uses medians.

| Measure | 900 | 901 |
| --- | ---: | ---: |
| Time per inspection | 4.90 ms | 4.41 ms |
| Go allocation traffic per inspection | 3.84 MB | 0.50 MB |
| Process CPU | 1.74 s | 1.46 s |
| Maximum resident memory | 23.16 MiB | 21.70 MiB |
| Peak physical footprint | 12.93 MiB | 11.61 MiB |

Separately, checking one location against 8,192 unrelated catalogue entries took 300 µs and 68 µs in builds 900 and 901. Checking a host-specific preference took 279 µs and 53 µs. Each sample included 5,000 checks. [Individual benchmark samples](../../dist/native/Comparisons/900-901/samples.json.gz).

## Packaged helpers

Nine alternating warm inspections per signed helper used 129 generated apps and 130 LaunchAgent plists. Both helpers returned the exact verified program as measured, kept the uncertain service and created no global scan. Median inspection time went from 84.32 to 82.29 ms and helper CPU from 196.59 to 190.46 ms. Resident memory after inspection went from 30.41 to 28.72 MiB. The median physical footprint at that point increased from 12.47 to 12.74 MiB. The median of the lifetime peak readings fell from 14.36 to 12.81 MiB. These are samples from two long-lived helpers in this workload. [Recorded samples and helper identities](../../dist/native/Comparisons/900-901/signed.json.gz).

The installed-app packaged fixture passed 19 checks, including duplicate installations, kept data, changed references and exact Trash/Undo. The historical-app fixture passed four checks, including reinstall after review and keeping uncertain service configurations. Both used generated files. [Installed fixture](../../dist/native/Comparisons/900-901/installed.json.gz) and [historical fixture](../../dist/native/Comparisons/900-901/absent.json.gz).

All 30 Go packages with tests passed. The full walk and apps race suites and targeted vet checks passed. The nested-read regression retained outer names and metadata through multiple inner visits. The existing 9,000-entry test covers streaming and mid-read cancellation.

## Startup and idle in the desktop app

Three alternating measured launches per build opened a small saved scan after warm-up. The in-process workspace appearance milestone had a median of 371 ms in 900 and 378 ms in 901. During four idle seconds, the desktop used a median of 0.10 and 0.11 ms of CPU respectively. Both helpers recorded zero CPU time in that interval and neither process wrote to disk. Fixture fingerprints matched and each helper exited on quit. Two foreground test attempts stopped at the display preflight with `displayUnavailable`. The time to visible content after a Library click and frame pacing remain unmeasured for 901. [Startup stages and process samples](../../dist/native/Comparisons/900-901/startup.json.gz).
