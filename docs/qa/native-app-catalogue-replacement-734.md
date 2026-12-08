# Retire an app’s file check when the catalogue observes a replacement

Build **0.8.488 /734** revalidates the active app check after both foreground catalogue loads and background refreshes. A confirmed change to the bundle or its metadata observation clears the earlier file list and selection. If the same path is selected, the new app starts its own check. Review requires the fresh inspection ID.

A partial catalogue can report a specific replacement. An omitted row in a partial result alone leaves the earlier check available. A complete catalogue can retire a missing app. A matching inspection can remain current when the catalogue catches up with it. A change elsewhere in a complete catalogue can leave the same app’s earlier files available for reading while its removal proof expires.

## Comparison

The mounted fixture changes the catalogue entry at the same path from Archive Studio to Render Studio. The old cache is checked before the catalogue reload. On the 733 source, the selected row changes while the inspector retains Archive Studio’s **Ready to review** state and its removal scope. The 734 inspector identifies Render Studio and shows a fresh check in progress. [Compare both appearances](../../dist/native/Comparisons/733-734/apps.html).

The 733 source failed 12 assertions. The corrected test verifies that the old inspection cannot prepare a review, captures the single new request, and repeats the same catalogue load while that request is held. When the new request finishes, its report owns the only selectable location and the earlier draft remains clear.

## Verification

The initial suite passed 71 XCTest cases and one Swift Testing case. The remaining assertion compared the app review's document coordinates after returning from outside locations. It read 54 points before leaving and 88 after returning on both 733 and 734.

The 734 source replay measured the viewport at 820 × 277 points throughout. The lazy document's estimated height changed from 885 to 1,023 points. Raster measurements in the 820 × 640 sheet placed all four visible file titles one point lower after returning in both appearances. The viewport retained the same files, visible order and row spacing. The regression now checks the viewport and the rendered positions of three fully visible rows, with two points of tolerance. It also verifies both search queries and checks that Return can execute only from the proposed items. [Compare the same review before and after returning](../../dist/native/Comparisons/733-734/review-position.html).

A control that deliberately moved the clip by 34 points on return failed all three row-position assertions in both appearances. After removing the injected movement, the focused selection passed 104 XCTest cases and nine Swift Testing cases. Its one environment-gated integration case passed separately against the signed 734 helper. That probe covered private folder search, PNG and PDF preview, exact-keeper review, Trash and Undo, then removed the fixture after the helper stopped.

A foreground copy of the signed 734 bundle ran with a unique local identity and an owned sandbox. It inspected Archive Studio QA, then observed Render Studio QA at the same path. The two old choices were cleared. Selecting the new cache opened a data-only review with exactly that cache and kept the app installed. After discarding the review, the helper reported an empty review queue and zero recorded operations. Both bundle and cache fingerprints matched. The fixture app and helper both exited.

The prepared bundle passed strict local signature verification. The packaged app inspection probe passed 17 checks, including configuration references, scope, reset, removal and byte-for-byte Undo in its own sandbox. The probe recorded 16 inspection intervals between 31.2 and 45.1 ms, with a median of 37.6 ms. These intervals cover the helper fixtures.

## Launch and idle comparison

The signed 733 and 734 bundles ran on Mac14,9 with macOS 26.7.1. The probe alternated build order for three pairs after a warm-up per build. Both used the same 28-file saved scan with two history snapshots, fresh desktop and helper processes, and warm OS caches. Startup used the app's internal workspace milestone. Idle sampling began after at least three seconds and covered four seconds per launch.

| Measurement | 733 median (range) | 734 median (range) |
| --- | ---: | ---: |
| Workspace mounted | 316 ms (304–521) | 386 ms (332–426) |
| Desktop CPU time during the idle window | 0.220 ms (0.042–0.269) | 0.081 ms (0.068–0.227) |
| Desktop physical memory footprint | 38.0 MiB (37.9–38.0) | 38.2 MiB (38.1–38.3) |
| Helper physical memory footprint | 7.9 MiB (7.8–8.4) | 7.7 MiB (7.5–8.3) |

The three paired workspace differences were +122, −134 and +16 ms for 734. The helper recorded zero CPU time in the sampled idle intervals for both builds. Fixture fingerprints matched and every helper exited. The sample covers a small saved scan and short idle windows. Sustained desktop CPU, memory, physical frame pacing and spoken VoiceOver remain open. [Raw launch and idle samples](native-app-catalogue-replacement-734-launch.json).
