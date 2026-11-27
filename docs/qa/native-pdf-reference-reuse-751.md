# Reuse the verified PDF reference during candidate changes

Build **0.8.505 /751** reuses the rendered reference thumbnail when switching Similar PDFs candidates on the same page. It holds one thumbnail for the active search. A new reference, page or catalog needs its own render. Retirement and expiry release the cached thumbnail. The existing native view keeps the same layout while the next candidate opens.

The helper checks both paths before and after the preview operation. A cache hit also reopens the reference under the existing local-only, no-symlink read policy, checks the file stamp and verifies the path before returning pixels. The candidate passes through the ordinary guarded read and render. A changed or unverified file invalidates the cache. Cached pixels carry no authority for file operations.

## Paired measurement

The native XCTest harness ran both sources in fresh processes on an arm64 Mac14,9, macOS 26.7.1, on AC with warm local APFS caches. The 750 harness included the measurement code with production sources from 750. Both used the same signed build 751 helper and the same generated fixture of 35 ranked PDFs and four skipped PDFs. After warming the second page, each batch switched 24 times between the same two candidates. Five pairs alternated the run order. CPU is user plus system time of the Swift XCTest process during the batch. Elapsed time includes both helper checks per request.

| Per 24 switches, milliseconds | 750 median (range) | 751 median (range) |
| --- | ---: | ---: |
| Native process CPU | 62.1 (51.5–87.5) | 47.3 (45.7–69.8) |
| Elapsed time | 101.1 (84.8–130.2) | 81.5 (78.0–146.6) |

The median within-pair difference was -16.5 ms CPU and -17.7 ms elapsed. Four of five pairs were faster on both measures. Build 751 reused the reference raster on all 120 measured candidate switches. Build 750 rendered a new reference each time. The cached raster contains 1,769,472 decoded bytes in this fixture. Process memory, allocations after repeated use, dense real-world PDFs and physical display frame timing need their own measurements.

Use `scripts/native-image-ui-smoke.py <helper> <XCTest bundle> --measure-pdf` to run a single batch with a matching instrumented test bundle.

[Raw paired samples](native-pdf-reference-reuse-751.json) · [Compare builds 750 and 751](../../dist/native/Comparisons/750-751/pdf-benchmark.html)

## Verification

The opt-in PDF workspace fixture validates native view and image retention, candidate replacement, page and catalog cache boundaries, refusal after an in-place candidate edit, cache retirement and refusal after an atomic reference replacement that preserves byte count and modification seconds. The file-level regression also checks the same-size, same-second replacement directly at the native local read boundary. The fixture remains confined to its generated files and creates no global disk scan.

The first version of the extended fixture replaced the candidate atomically, which also invalidated the directory observation. The helper correctly refused the untouched comparison under that retired catalog. The in-place edit now tests an isolated file identity change, and the atomic replacement separately tests the retired directory and reference path.

The packaged app passed strict local signature verification. The packaged helper passed six bound-location checks, including exact duplicate search, replacement refusal and preserving the prior scan. The 36-case focused Swift run had two scheduled integration skips, subsequently exercised against the packaged helper. [Packaged checks](../../dist/native/Comparisons/750-751/packaged-checks.json).

The complete package test run finished with 1,174 XCTest cases, seven conditional skips and zero failures. All 356 Swift Testing cases passed. The native image and PDF integrations passed separately with the signed helper.
