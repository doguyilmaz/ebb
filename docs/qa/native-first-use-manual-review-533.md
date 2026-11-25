# First scan with no automatic cleanup suggestions

Build **0.8.287 /533** distinguishes automatic cleanup suggestions from selecting files in Browse. When the scan yields no suggestions, Storage offers **Browse files** and opens the selected scan's file list. If suggestions fail to load, the same route remains available and the separate retry stays visible. When suggestions are ready, the original cleanup workflow is available under **Review suggestions**. The action and its surrounding panel keep their position across these states.

## Reproduction in build 532

The signed helper started without a saved result. The native app opened its first-use screen, then selected an owned mounted APFS image using the folder picker. Studio Archive had 7.68% free space and 2,805 files. Storage showed a low-space warning and Project Archive as the largest item. The Cleanup review panel displayed 0 B, claimed no files were available for review and disabled its action. Browsing Project Archive nonetheless produced a valid, single-file Trash review for `Review Copy.mov` with 50,331,648 bytes. Discard returned to the folder and preserved its checked file. The helper still had zero reviews and operations. The five named file hashes matched.

## Verification in build 533

| Step | Evidence in light and dark appearance |
| --- | --- |
| Open ebb with an empty saved-state folder | The welcome heading and location controls were visible. The visible workspace had no scroll area. |
| Choose and scan Studio Archive | The helper published the image's exact selected identity and 2,805 files. Storage showed the low-space state, the leading folder and **No suggestions**. |
| Choose **Browse files** | The button opened the same scan's List view. At the live window size it occupied the same frame as the prior disabled action. |
| Inspect and review `Review Copy.mov` | The file detail showed the exact path. The service prepared one unblocked Trash item with 50,331,648 bytes. |
| Discard | The same folder, List mode and checked row returned. The five payload hashes matched and the service had zero pending reviews and zero operations. |

Both appearances used a fresh isolated engine and the same mounted APFS image. The journeys were recorded as separate first-launch walkthroughs. The mounted test compares the suggestions, no-suggestions and failed-read states at both default and minimum workspace dimensions in both appearances. It verifies the heading and action placement, the available route and the absence of a landing scroller. The OCR check uses the shared heading for the horizontal anchor because different button labels have different initial glyph bounds. The live accessibility frames verify the control itself.

The full native suite passed 1,244 tests with seven fixture-dependent skips. The packaged helper passed bound scan, source-replacement refusal, app inspection, Trash and Undo smoke checks. Strict signature verification passed. Build 532's executable, helper and Info.plist matched their recorded hashes. This covers the local mounted-image journey. Physical frame pacing, spoken VoiceOver order, mounted cloud providers and the distribution screenshot remain open.
