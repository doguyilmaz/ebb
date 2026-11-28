# Finish Browse opening feedback with the arriving map

Build **0.8.534 /780** clears the matching folder-opening request in the same main-actor turn that publishes the verified map. The page previously cleared that request after its awaiting parent task resumed. The map and Contents could already be showing the destination while the toolbar still displayed “Opening…”. The windowed and expanded Browse charts share the request. A held read still keeps the earlier map visible, and the failure and cancellation paths retain their own checks.

The extended held-response test failed against the build 779 source. Its map subscriber received the verified destination with `pendingFolderPath` still set. It passes on 780. The wider run passed 138 XCTest and 41 Swift Testing tests, including the native map, Browse file list, expanded layout, held reads and cancellation. Both prepared app bundles passed deep strict ad-hoc signature verification. The exact 780 helper passed seven bound-scan, removal-review and duplicate checks using owned generated files.

## Foreground comparison

The same 16,800-file saved fixture ran on Mac14,9 under macOS 26.7.1. A warm-up pair preceded three alternating measured pairs. All 60 measured navigation steps reached the exact destination with the owned window in front and the same window bounds at both endpoints. The source and saved data fingerprints matched after the runs, and the helpers exited.

A temporary diagnostic copy of the pointer probe sampled a 920 × 600 WindowServer stream. It retained a frame when either the workspace sample or a separate toolbar sample changed. The after-capture analysis counted exact 8-bit RGB channel differences in the map, toolbar and Contents bands. It identified the new map by at least 10,000 map pixels with a channel delta above 24. The comparison includes both first map frames and the frame in which the 779 toolbar clears.

| Measured Blocks folder entry | 779 | 780 |
| --- | ---: | ---: |
| Click to first destination map, three frame-capture runs | 251.0, 259.7, 253.5 ms | 264.1, 263.8, 264.5 ms |
| Later frame clearing “Opening…” | 3 of 3, 14.8–15.5 ms after the map | 0 of 3 |
| Largest channel delta inside the map after the first destination frame | 1/255 | 1/255 |

The earlier exact-signature tail therefore includes low-amplitude variation at chart label edges. The instrumented runs show both the map and Contents making their large changes on the first destination frame. The remaining visible change on 779 is in the toolbar. Two earlier diagnostic 779 launches showed its dismissal after 32.8 and 64.3 ms with a separate sampling configuration. Timing from the synthetic click includes input and presentation observation. The measured first map still takes about a quarter of a second, and this change does not establish a first-response speedup.

## Standard probe and resources

The standard probe repeated three alternating pairs after warm-up. Another 60 actions reached their exact destinations with unchanged endpoint geometry and matching fixture fingerprints. This run retains the exact pixel signature to compare with older measurements.

| Median (range) | 779 | 780 |
| --- | ---: | ---: |
| First changed Blocks frame | 244.9 ms (244.6–257.9) | 257.0 ms (231.9–264.5) |
| First window from a fresh process with warm OS caches | 289.4 ms (277.0–293.6) | 311.5 ms (304.9–332.6) |
| Desktop CPU for the ten-step route | 1548.0 ms (1503.9–1569.4) | 1494.1 ms (1451.8–1504.5) |
| Helper CPU for the ten-step route | 5.82 ms (5.51–6.27) | 5.05 ms (3.44–5.91) |
| Desktop lifetime peak footprint | 72.33 MiB (72.03–72.42) | 72.75 MiB (72.58–72.80) |
| Helper lifetime peak footprint | 11.83 MiB (11.38–12.17) | 11.70 MiB (11.50–11.80) |

The first-window time was higher for 780 across this standard series, and the first Blocks-frame ranges overlap. The instrumented series recorded a higher 780 desktop CPU median, while the standard series recorded a lower one. These short runs leave startup attribution, physical display timing and sustained resource use open.

[Frame comparison](../../dist/native/Comparisons/779-780/transition.html) · [Standard navigation](../../dist/native/Comparisons/779-780/navigation.json) · [Instrumented navigation](../../dist/native/Comparisons/779-780/instrumented-navigation.json) · [Pixel counts and bounds](../../dist/native/Comparisons/779-780/frame-deltas.json) · [Packaged helper checks](../../dist/native/Comparisons/779-780/helper-smoke.txt)
