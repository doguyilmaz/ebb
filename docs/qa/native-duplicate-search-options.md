# Repeat the saved duplicate search

Build **0.8.232 /478** puts the saved scope and minimum size beside its result. When the toolbar differs, **Repeat last search** uses the recorded folder, exact byte threshold or reference file. **Search with options** uses the location and target currently shown in the toolbar. Once the options and result agree, the toolbar shows a single **Search again** action.

The smallest preset now reads **1 MiB**, matching the engine's 1,048,576-byte floor. The saved record can display a threshold from the CLI that falls between the native presets. Its help text contains the exact byte count. Results without a recorded minimum can be searched again using the current options. The saved repeat is available only within the current disk scan or the still-selected independent folder. A queued repeat is refused if the connection, displayed result or observed disk source changes before dispatch.

| Action | Scope | Minimum | Result |
| --- | --- | --- | --- |
| Repeat last search | Projects | 1,234,567 bytes | Two copies of Field Notes.dat |
| Search with options | SampleDisk | 10,000,000 bytes | Two copies of Archive media.dat |

[Saved result with different toolbar options](images/duplicates478-saved-search.png), [after applying the toolbar options](images/duplicates478-applied-options.png).

## Verification

- The source fixture saved a Projects-only result using the CLI and opened it from a fresh native preference domain. The two 13-step macOS replays passed in 5.7 and 5.8 seconds. Each wrote a new result with the exact saved folder and threshold. A separate live Apply run produced exactly the Archive pair at the higher threshold and the scope shown in the toolbar.
- The isolated app used the final Swift source and the previous signed helper for the live journey. Both result requests stayed inside its owned sample disk. The scan ID and all four fixture hashes matched afterwards. No cleanup plan was created.
- Focused tests verify the two request bodies, rejection after result and scan replacement, older and unsupported results, an expired independent folder replay with its original reference file, and light/dark action and text placement at a 1,112-point workspace width. The full Swift run reported 890 XCTest cases with seven skips and zero failures, plus 277 passing Swift Testing cases. The helper bundled with 478 passed the native integration suite. Both comparison apps verified with strict signatures, and the 477 hashes matched.

The desktop checks its observed source before sending a repeat. The existing service contract resolves the requested folder against its current scan and remains the authority for file access. This build does not establish the separate foreground first-frame drawing result or whole-app interaction performance.
