# Edit the exact-copy draft beside the file details

Build **0.8.608 / 854** lets the user choose **Keep this copy** or change **Review this copy** while both recorded locations and modification times are visible. The files stay in their original columns when the keeper changes. Each column names the distinguishing folder above the full path. The footer shows how many files in the whole match will enter review and how many stay in place, including copies outside the open pair.

Actions apply to the local draft. Each action checks the search revision, filter and exact pair that presented it. A changed preview or another comparison retires those controls. The regular review still runs the helper’s file and keeper checks before offering approval.

## Verification

- The broad duplicate and review regression run executed 206 XCTest cases, with two conditional skips, and 16 Swift Testing cases. The final layout and plan rerun passed all 28 cases. Mounted tests verify both appearances, matching timestamp positions within the limits of OCR, different times on the same day, and refusal to edit a third file from an older pair.
- The signed foreground runs use three byte-identical files with long shared directory tails and the same accented and CJK filename. The light run loads both native PNG previews. The dark run uses data files. In 854 the user keeps the right-hand copy and excludes the former keeper while the sheet stays open at 760 × 444 points. The review contains only the third exact path with a Trash action, and names both other paths as retained. Discard leaves no operation and preserves the three copies and the unmatched original. The file identities, modification times, digests and saved scan all match their initial values.
- Strict bundle signature verification and all seven packaged-helper tests passed. The tests include bound duplicate detection, refusal after source replacement and exact mixed-review discard. The live draft replays use synthesized input.

**Done** dismissed the sheet in both appearances. Process-targeted synthetic Escape did not dismiss it in the replay, and the system event probe could not send a foreground key. Physical keyboard dismissal and spoken VoiceOver remain open.

[853–854 captures and exact review reports](../../dist/native/Comparisons/853-854/comparison.html)
