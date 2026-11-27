# Measure process launch before SwiftUI initializes

Build `0.8.427 /673` records `entryPoint` under the existing `EBB_STARTUP_TIMING` flag. This marker runs at the beginning of the Swift application entry point. The probe verifies that it precedes application initialization and continues to accept preserved builds with the earlier marker set. The two reported intervals separate process start through entry and entry through app initialization.

## Slow build 672 first run

The saved-scan warmup reached `appInitialized` at 1,119.8 ms. The next launch reached it at 10.2 ms. Initialization through workspace mount took 355.4 and 339.7 ms respectively. The bundled helper had not launched during the long interval before the first app marker.

The system log for the exact isolated app bundle recorded the ad-hoc desktop executable at 05:26:48.495 in `amfid`. `syspolicyd` recorded its Gatekeeper scan result at 05:26:49.601. That 1.106-second interval overlaps the measured delay before the first app marker. The separate foreground warmup also recorded these two events 0.694 seconds apart for its build 672 copy, before the helper executable appeared in the system log. This evidence is specific to the first launches of the locally signed QA copies. The window difference in repeated foreground measurements, and first launch of a distribution-signed package, have separate verification scope. [Build 672 resource evidence](native-resources-672.md).

## Entry marker verification

The launch probe used isolated ad-hoc signed copies of the prepared applications on the same Mac14,9 and macOS 26.7.1. Three measured pairs followed one warmup per build and scenario. The probe used an empty profile and a saved scan with 16,800 generated files. Both profiles preserved their expected file and saved-scan fingerprints. All 16 helpers exited after their app stopped.

Build 673 first entered Swift at 559.5 ms in the empty-profile warmup. App initialization followed 0.23 ms later. The system log for the same desktop executable recorded the `amfid` event and Gatekeeper result 548 ms apart. The later opening view mounted 193.2 ms after Swift entry. The next scenario reused the staged bundle and reached entry at 9.9 ms on its warmup.

| Warm-cache metric, median (range) | Empty profile | Saved scan |
| --- | ---: | ---: |
| 673 process to Swift entry | 13.6 ms (8.2–19.7) | 19.5 ms (8.1–19.6) |
| 673 Swift entry to app initialization | 0.11 ms (0.10–0.19) | 0.13 ms (0.10–0.15) |
| 672 workspace mounted | 359.6 ms (320.6–395.2) | 351.9 ms (328.4–359.3) |
| 673 workspace mounted | 388.4 ms (318.6–415.4) | 400.8 ms (320.6–453.3) |

The first-run sample places the long interval before the Swift entry point. Warm-cache ranges overlap in both scenarios. Distribution-signed launch and the repeated foreground window observation remain open. [Raw startup measurements](native-startup-entry-673.json).

The signed prepared build is stored at `dist/native/Prepared/0.8.427-673/ebb.app`. After verification, the temporary build and benchmark workspace with 1,759,412,224 allocated bytes was removed. All ten files in the 672 and 673 prepared bundles retained their fingerprints.
