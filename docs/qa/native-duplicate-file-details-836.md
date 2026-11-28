# Compare the recorded details of two exact copies

Build **0.8.590 / 836** opens a two-column file comparison from either **Details** button. The selected match and the copies list stay in place behind it.

| Before | After | Effect |
| --- | --- | --- |
| Each Location button opened a separate sheet | Either Details button shows both full paths, with individual copy buttons | Verify the two folders together before deciding which copy stays |
| Cards displayed only the modified day | Aligned local timestamps include hours, minutes and seconds | Distinguish changes on the same day |
| Role and location were in separate surfaces | The same columns name the kept copy and the other copy’s current draft status | Read which copy stays beside its selected location |

The sheet labels these fields as details recorded during the search. A new result dismisses the older sheet, and a changed preview retires details for that match. The Details controls leave the draft unchanged. Review and approval remain separate actions.

## Verification

The fixture uses three pairs of exact matches, a PNG, a single-page PDF and a data file. The two paths in each pair share a long directory suffix and an accented and CJK filename. Their timestamps are 86 seconds apart on the same day. The underlying engine reports three content-verified groups. The replay also loads the kept PNG and PDF in the native preview before opening the comparison.

The locally signed 835 and 836 apps ran at 1200 × 792 in light appearance and 1380 × 900 in dark. The 836 pointer captures show both dates, separate full paths and no default blue focus ring around Copy location. Open and return captures retain the window dimensions. The native outline also retains its viewport in the mounted comparison tests.

Both 836 replays changed the keeper for the PNG and verified the resulting review contained only its former keeper. The same signed helper verified the exact kept and proposed path in the PDF and data file reviews. The replays discarded every unapproved review, recorded zero file operations and preserved source and saved scan bytes, inode and modification times.

The final Swift run executed 147 XCTest cases with one conditional skip and zero failures. The dedicated metadata test checks both column bounds, matching baselines for the timestamps, distinct times on the same day and separate path controls in light and dark. The packaged helper passed seven bound scan, duplicate and file review checks.

Done dismissed the details in both modes. Injected Escape dismissed an earlier dark replay and did not dismiss the two final pointer replays. Physical keyboard and VoiceOver verification remain open.

[835–836 captures](../../dist/native/Comparisons/835-836/comparison.html) · [Exact review evidence](../../dist/native/Comparisons/835-836/verification.json) · [Packaged helper checks](../../dist/native/Comparisons/835-836/helper.txt)
