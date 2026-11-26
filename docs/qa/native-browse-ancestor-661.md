# Keep the departed branch visible when returning in Browse

| Before | After | Why |
| --- | --- | --- |
| The workspace parent control restored a branch in Blocks and Columns. Rings lost the branch and its readout. | Each map restores the departed branch after the parent arrives. Rings retains its pointer path transition. | The same action leaves the same orientation cues in all three modes. |
| Skipping levels through a breadcrumb cleared the map, Contents highlight and caption. | A return to an ancestor highlights the direct branch that contains the folder just left. The row and caption use that same branch. | The user can see where they came from even when direct children are several levels above the departed folder. |

The branch highlight uses the current scan revision. Cleanup checkboxes and the retained Contents scroll position are independent. The implementation reuses the existing native map, caption and row feedback.

Two regression checks recorded 11 failures before the change. The new checks cover a direct return and a two-level breadcrumb jump across Rings, Blocks and Columns. The nested fixture uses a long name with diacritics, a 512-point map, and Reduce Motion. Assertions cover the exact map item, linked Contents row, full caption title and retained cleanup selection. The broader focused run passed 126 XCTest and 38 Swift Testing cases, including keyboard return, scroll restoration, layout, motion and stale-action checks.

The full Swift suite passed 1,072 XCTest and 332 Swift Testing cases with seven optional XCTest skips. Prepared build 661 passed strict code signature verification and five packaged helper smoke checks.

The first release-copy launch did not use the intended sandbox. The corrected foreground check mounted the production Browse views in an isolated native window connected to build 661’s helper and an owned three-file saved scan. Two Argent runs each passed all 14 actionable checks. Both opened Rings, drilled into the folder with `report.bin`, then used the root breadcrumb to skip two levels. The final caption and map identified `Client projects — München` as the departure branch. All three fixture fingerprints matched after both runs. Blocks and Columns are covered by the mounted Swift tests. Foreground evidence covers input and visible selection in Rings. Display presentation timing and whole-app resource use remain open.
