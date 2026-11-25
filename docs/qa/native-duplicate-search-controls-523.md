# Keep the duplicate search actions readable

Build **0.8.277 /523** lets the primary search action size from its longest label. The action keeps the same slot through starting, stopping, and completed states. The folder and reference labels can shorten in the middle. Scope controls and the last search's recorded minimum retain their text.

The result line presents the last search's location, minimum and time as separate fields and reads them together in accessibility. **Repeat last search** uses the saved search. The primary action's help gives the exact folder and file or byte threshold it will send.

## Verification

- The layout regression uses the app's production font at 900 and 1,112 points with long current folder, saved folder and reference file names. It checks the full action text, recorded 1 MiB minimum, repeat action and current scope controls in dark and light. The focused suite passed 49 tests, with the separate owned-helper test skipped in that run.
- The full Swift suite passed 1,236 tests with seven fixture-dependent skips.
- The live dark window showed both fully rendered actions with a long current folder and a long earlier folder. **Repeat last search** reran the earlier nested folder at exactly 1,048,576 bytes. **Search with options** searched the shown folder at exactly 10,000,000 bytes and returned its distinct pair. The primary action became **Search again** in the same measured bounds. The Compare outline also kept its bounds. All five fixture files and the scan ID matched afterwards. No review or cleanup operation was created.
- The separate native folder-store probe passed against the packaged helper. It covers independent folder search, guarded PNG and PDF previews, exact-keeper review, Trash and byte-for-byte Undo with owned files.
- Build 523 passed strict deep signature verification. The previous bundle's desktop executable, helper and Info.plist matched their recorded hashes.

The checks cover button sizing, result identity and the recorded viewport geometry. Physical frame timing remains open.
