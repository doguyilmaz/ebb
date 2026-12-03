# Returning to app file checks

In Apps, select an installation, switch to Left behind, then immediately return to Library. Build 889 starts the selected installation’s check on entry, even if the previous job is still stopping. Returning to a watched, missing app follows the same rule and uses the selected watch candidate. An app opened from a review is selected before its check starts. Opening a dropped app waits for the catalogue to verify its identity.

A previous inspection can supply read-only rows while the new result is pending. The service must release its previous job before starting the replacement. Only the current, completed inspection can authorize removal. Pressing Stop and staying on the same tab keeps the check stopped.

App and related-file byte totals now travel with the prepared inspection. Updating a row, choosing files or changing window state can reuse those totals. List cells also skip folder-label construction when the row already has a caption or installation hint.

## Verification

The focused suites passed 111 XCTest cases and 40 Swift Testing cases. One additional XCTest requires a running helper and is exercised separately. The navigation regressions change tabs before the main actor can finish retiring the previous check. They cover both Library and Left behind, direct sidebar entry, returning from a review, pending app intake, an explicit Stop, and the absence of removal authority during a check. Existing tests verify ownership on delayed cancellation, protected paths, incomplete sizes, and scroll anchors in the list and icon views.

The separate owned-helper test passed with the packaged service. The native file watcher observed the disappearance of a fixture app, its remaining data was reviewed and moved to Trash, and Undo restored it. The temporary home was removed after all owners exited. [Helper verification](../../dist/native/Comparisons/888-889/absent-store.json).

## Window navigation

Two paired runs started the packages in opposite orders. Each used 128 generated applications and two saved scans on an M2 Pro. Across eight measured launches, 144 synthetic pointer clicks reached their expected destinations in foreground, uncovered windows with unchanged bounds. The saved scan and input file fingerprints matched after the runs, and every helper exited. The pointer test checked the visible page independently through Accessibility. The capture sampled the workspace interior with the cursor excluded.

| Destination | 888 | 889 |
| --- | ---: | ---: |
| Apps | 210 ms | 205 ms |
| Library from Left behind | 163 ms | 151 ms |
| Updates from Library | 124 ms | 149 ms |
| Left behind from Updates | 46 ms | 42 ms |
| Return to Left behind from Storage | 57 ms | 67 ms |

Each value is the median time to the first frame in which at least 1% of sampled pixels changed by more than 24 channel levels. There were eight observations per destination. Library's last change meeting that threshold occurred at 246 ms on 888 and 242 ms on 889. Small changes continued to 681 and 672 ms respectively. No sampled pixel exceeded the 24-level threshold on those final frames. The capture does not measure when a following click can be accepted. Over two navigation circuits, median desktop CPU time was 4.30 s and 4.25 s respectively. The median of the highest sampled desktop RSS per run was 146.1 and 145.4 MiB. The corresponding helper values were 0.72 and 0.71 s CPU and 28.1 and 28.5 MiB RSS. [First order](../../dist/native/Comparisons/888-889/pointer.json.gz) and [reversed order](../../dist/native/Comparisons/888-889/reverse.json.gz).

Updates was slower in both run orders. A separate diagnostic sampled the 889 process during each tab switch. The main-thread stacks included SwiftUI layout sizing, AppKit layout, Updates view construction, and the retained app-file workspace. On return to Library, the samples also included native list and visible cell construction. These stacks identify work present during the interval. They do not establish which operation caused the difference between builds.
