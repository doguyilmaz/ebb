# Returning to the Apps library on build 867

Scroll down in Apps, open Storage, then return to Apps. Build 866 lost the reading position once Storage had finished appearing. In a signed-package comparison using 128 generated application bundles, the first visible app changed from Harbor 074 to Harbor 000. Switching from List to Icons and back had the same effect. Build 867 kept Harbor 074 through Harbor 082 visible on both trips. The probe read the actual visible table rows through macOS Accessibility. Both isolated apps and helpers exited, and the fixture fingerprints matched. [Visible rows from both builds](../../dist/native/Comparisons/866-867/viewport.json).

Each layout remembers its first visible installation and its offset in the viewport when the native view is dismantled. Returning resolves the installation in the current listing. A different filter, source, sort order or explicit request to show an installation takes precedence. The two saved positions belong to the session and hold no views, cells or icon images.

A mounted-window test scrolls both layouts into a row, leaves Apps, adds two larger apps ahead of that row, and reopens Apps. It checks the original installation and nine-point offset within one point. It then explicitly requests the already selected app and verifies it is visible. The old build failed the first return in both layouts. The focused suite passed 34 XCTest and 27 Swift Testing cases. [Regression test](../../macos/Tests/EbbDesktopTests/AppLibraryReturnTests.swift) · [Earlier result](../../dist/native/Comparisons/866-867/before.log) · [Focused suite](../../dist/native/Comparisons/866-867/final.log).

The full Swift package run passed 1,281 XCTest cases and 384 Swift Testing cases. Eight opt-in checks were skipped. [Full suite totals and skip reasons](../../dist/native/Comparisons/866-867/full-suite.log).

## Navigation cost

Three alternating measured launches per package each completed three Storage → Clean up → Apps → Storage circuits after warm-up. All 54 measured destinations passed the route checks. Timing includes the visible inspector updates after navigation. The separate reading-position check scrolled the list. The timed route opens it at the top.

| Median | 866 | 867 |
| --- | ---: | ---: |
| First visit to Apps, last material pixel change | 331 ms | 333 ms |
| Return to Apps, first material pixel change | 160 ms | 156 ms |
| Return to Apps, last material pixel change | 279 ms | 274 ms |
| Desktop CPU across three circuits | 2.66 s | 2.65 s |
| Helper CPU across three circuits | 0.57 s | 0.54 s |
| Desktop lifetime peak physical footprint | 65.0 MiB | 65.8 MiB |
| Helper lifetime peak physical footprint | 12.7 MiB | 12.9 MiB |

The change fixes where the user lands. The small timing differences across these launches do not establish a speedup. The last material pixel change measures the last sampled channel difference above 24 during a 650 ms capture. [Frame and resource samples](../../dist/native/Comparisons/866-867/review-pages.json.gz) · [Benchmark](../../scripts/native-launch-benchmark.py).
