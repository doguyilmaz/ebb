# Apps catalogue refresh and secondary pages on build 868

A cached Apps page used to retire an in-flight catalogue read. In a held-response test, the helper returned a newly added app, but the store kept the old one-app catalogue. A passive page load also published the idle loading flag twice. Build 868 accepts the refreshed catalogue with one request and no global loading notification. A forced reload still supersedes an older read. Leaving during a real load still clears the loading indicator and prevents its retired result from publishing. [Regression tests](../../macos/Tests/EbbDesktopTests/AppLibraryRefreshTests.swift).

Opening Updates or Left behind used to construct a hidden Library table and inspector. The native view now mounts the library when it is first shown. After that visit, changing tabs keeps the table instance and its reading position. A mounted-window test checks both secondary entry points with 128 installations. The focused run covered the installed library, app updates, freshness, intake, removed-app observation and workspace refresh. [Mounted tests](../../macos/Tests/EbbDesktopTests/AppLibraryReturnTests.swift) · [Before](../../dist/native/Comparisons/867-868/before.log) · [After](../../dist/native/Comparisons/867-868/after.log) · [Cancellation and return checks](../../dist/native/Comparisons/867-868/final.log).

## Packaged navigation

On the same Mac, both locally signed packages used the same sandbox catalogue of 128 generated apps. After warm-up, three alternating measured launches per build each completed two circuits from Storage through Library, Updates and Left behind. Each circuit returned to Storage twice before re-entering Apps with the previous secondary tab selected, then revisited Library and finished on Storage. All 108 measured actions reached the expected accessible content, with an unobscured foreground window and unchanged outer window bounds.

| Median | 867 | 868 |
| --- | ---: | ---: |
| Apps opens on Library, last material change | 320 ms | 312 ms |
| Apps reopens on Updates, last material change | 163 ms | 90 ms |
| Apps reopens on Left behind, last material change | 142 ms | 61 ms |
| Library selected after returning to Left behind, last material change | 230 ms | 256 ms |
| Desktop CPU for two circuits | 5.03 s | 4.29 s |
| Helper CPU for two circuits | 0.70 s | 0.69 s |
| Desktop lifetime peak physical footprint | 66.7 MiB | 66.1 MiB |
| Helper lifetime peak physical footprint | 12.9 MiB | 12.2 MiB |

Each destination median uses six visits per package. The Library tab after Left behind now pays its initial construction cost when selected. The last material change is the last sampled RGB difference above 24 within the 650 ms capture. These samples include visual status updates and do not measure the earliest time a control accepts input. The fixture kept its source and saved-scan fingerprints. Each helper exited with its app. [Frame and process samples](../../dist/native/Comparisons/867-868/apps-pages.json.gz) · [Route](../../scripts/native-navigation-probe.swift).

A separate signed 868 session reopened Apps directly on Updates. With that pane visible, the probe moved a generated bundle into the fixture Applications folder. Selecting Library showed 129 apps. Moving the bundle back out while Library stayed open returned the count to 128. The 162 fixture and saved records retained their original bytes and timestamps. [Observed result](../../dist/native/Comparisons/867-868/catalogue.log).

## Allocations over repeated returns

Two more sessions of the signed 868 package enabled lightweight malloc stack logging for the desktop process. Each opened Library, Updates, Storage and then Apps again seven times. The first session used macOS Accessibility to press controls and read labels. The second sent mouse clicks to the foreground fixture window and verified the destination text with ScreenCaptureKit and Vision OCR. It made no Accessibility requests. Both sampled the desktop with Apple's leaks tool on Updates after trips one and seven.

| Reported bytes | After one trip | After seven trips | Difference |
| --- | ---: | ---: | ---: |
| Mouse and OCR | 19,008 | 19,536 | +528 |
| Accessibility actions and queries | 41,632 | 87,408 | +45,776 |

Both modes reported three root cycles allocated through App Intents. Every other reported root stack included AppKit’s accessibility observer teardown. Those root counts went from 4 to 15 with mouse input and from 478 to 1,437 with accessibility actions and queries. This is a repeatable route with observed allocation growth. The stacks identify where memory was allocated. They do not establish who owns the outstanding allocations or predict long-session growth. Real VoiceOver use remains open. [Root counts](../../dist/native/Comparisons/867-868/allocations.json) · [Accessibility report](../../dist/native/Comparisons/867-868/cycle-7.txt.gz) · [Mouse report](../../dist/native/Comparisons/867-868/pointer-7.txt.gz).

The full Swift package run passed 1,284 XCTest cases and 384 Swift Testing cases. Eight opt-in checks were skipped. [Totals and skip reasons](../../dist/native/Comparisons/867-868/full-suite.log).
