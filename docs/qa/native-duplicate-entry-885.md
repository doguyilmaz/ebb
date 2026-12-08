# Returning to a duplicate photo comparison

Build 884 recorded a 142 ms return to Duplicates in a four-photo fixture. The driver sent an Accessibility press, which returned after 86 ms. The first changed sample from the window interior arrived at 142 ms. This measurement alone cannot attribute the delay to decoding photos.

A main-thread sample of the prepared app during navigation showed SwiftUI rebuilding its Settings scene and constructing the service controller and reader. Both copied the process environment even though the active page was Duplicates. Build 885 creates this pair on the first visit to the service interface and reuses it for that workspace. The two sidebar marks also reuse their original vector images across view updates.

The `duplicates-pointer` route in `scripts/native-launch-benchmark.py` clicks the Storage and Duplicates sidebar controls. It returns once with both previews unopened, opens the two photos and an alternate copy, then returns with the earlier previews in the cache. The probe checks the destination, the two restored preview roles, the selected sidebar item and the window bounds. ScreenCaptureKit samples the workspace interior with the pointer excluded.

## Paired observations

On the same Mac, each build completed one warm-up and two measured launches in alternating order. All 56 measured actions reached their expected state. The fixture photo bytes and saved snapshots passed the fingerprint check, and every measured app and helper exited. Each build contributed two first visits, two unopened returns and four returns with restored photos. The figures below are medians. [Raw frames, checks and process counters](../../dist/native/Comparisons/884-885/navigation.json).

| Measurement | 884 | 885 |
| --- | ---: | ---: |
| First Duplicates visit | 134.8 ms | 130.6 ms |
| Return with neither preview opened | 138.9 ms | 149.9 ms |
| Return with both previews restored | 144.1 ms | 152.8 ms |
| Desktop CPU across all 14 actions per launch | 2.10 s | 2.16 s |
| Desktop physical footprint after the last action | 70.2 MiB | 68.3 MiB |

Restoring the photos accounts for little of the observed difference between the two return conditions. Both remain above 100 ms. These observations do not establish a navigation speedup, physical frame pacing, or long-session memory behavior. An earlier 884 pilot could not verify the kept-photo accessibility label after opening the second preview. The paired run used a larger accessibility traversal budget after the capture interval. It reproduced neither that omission nor a change in window bounds.

68 XCTest cases and nine Swift Testing cases passed across comparison, image inspection, workspace navigation, Settings and service review. The updated Settings navigation test also passed separately through the default workspace service.

The helper also passed 18 top-level Go tests across the app, cleaning and server packages. The cases included reviewing a chosen folder, retaining the reference copy, Trash and Undo, rejecting a replaced root, and checking the kept file again between extra copies. All ran on test fixtures.

## Page animation experiment

A temporary release binary replaced the workspace's section-change animation with a nil animation. The diagnostic and build 885 each completed two measured launches after warm-up, with the same pointer route. First workspace changes arrived at 92 and 97 ms in the diagnostic and 131 and 146 ms in 885. The last first-visit changes arrived at 242 and 264 ms and at 313 and 315 ms, respectively. The median difference on later returns was only about 7 ms. The capture verifies the destination after settling. It does not identify which intermediate frame first contains every row control. [Diagnostic comparison](../../dist/native/Comparisons/884-885/animation-control.json).
