# Retire an app’s file check when the catalogue observes a replacement

Build **0.8.488 /734** revalidates the active app check after both foreground catalogue loads and background refreshes. A confirmed change to the bundle or its metadata observation clears the earlier file list and selection. If the same path is selected, the new app starts its own check. Review requires the fresh inspection ID.

A partial catalogue can report a specific replacement. An omitted row in a partial result alone leaves the earlier check available. A complete catalogue can retire a missing app. A matching inspection can remain current when the catalogue catches up with it. A change elsewhere in a complete catalogue can leave the same app’s earlier files available for reading while its removal proof expires.

## Comparison

The mounted fixture changes the catalogue entry at the same path from Archive Studio to Render Studio. The old cache is checked before the catalogue reload. On the 733 source, the selected row changes while the inspector retains Archive Studio’s **Ready to review** state and its removal scope. The 734 inspector identifies Render Studio and shows a fresh check in progress. [Compare both appearances](../../dist/native/Comparisons/733-734/apps.html).

The 733 source failed 12 assertions. The corrected test verifies that the old inspection cannot prepare a review, captures the single new request, and repeats the same catalogue load while that request is held. When the new request finishes, its report owns the only selectable location and the earlier draft remains clear.

## Verification

The suite passed 71 XCTest cases and one Swift Testing case. The App review return test measured a scroll offset of 88 points after returning from outside locations, compared with 54 points before leaving. The same test reproduced that shift in both appearances on an exact 733 source archive. The shift remains open.

A foreground copy of the signed 734 bundle ran with a unique local identity and an owned sandbox. It inspected Archive Studio QA, then observed Render Studio QA at the same path. The two old choices were cleared. Selecting the new cache opened a data-only review with exactly that cache and kept the app installed. After discarding the review, the helper reported an empty review queue and zero recorded operations. Both bundle and cache fingerprints matched. The fixture app and helper both exited.

The prepared bundle passed strict local signature verification. The packaged app inspection probe passed 17 checks, including configuration references, scope, reset, removal and byte-for-byte Undo in its own sandbox. The probe recorded 16 inspection intervals between 31.2 and 45.1 ms, with a median of 37.6 ms. These intervals cover the helper fixtures. Sustained desktop CPU, memory, physical frame pacing and spoken VoiceOver remain open.
