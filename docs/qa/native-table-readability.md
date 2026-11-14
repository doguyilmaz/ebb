# Native table readability and visible sorting

Date: 2026-11-14. Candidate `0.7.1` / `225`.

| Before | After | Why |
| --- | --- | --- |
| Folder counts repeated under the name and in Files | One count in Files; inline count remains available when that column is absent | Reduce repeated text without removing information |
| Single-line names and numeric cells had different vertical baselines | Primary values centered, comparison bar below | Scan rows without zigzagging between values |
| Files column had 70 points and proportional digits | 100 points with monospaced digits | More room for large formatted counts |
| Header accessibility only named the action | Current ascending/descending/not-sorted state | Announce the same order shown by the chevron |

**[P2] Fall back from a hidden sort column.** Sorting List by Files and switching to Large files hid the selected criterion but kept using it. All visible headers said “Not sorted”, and the largest file could appear near the bottom. The native table now switches to descending Size when Files is absent. Visibility changes invalidate its cached rows, while selection continues to use paths.

GUI on build 224 reproduced the hidden criterion: Files descending → Large files showed no active sort and listed the 57.7 MB fixture after smaller files. The focused regression fixture failed both the expected criterion and row-selection assertions before the fix. **All 97 release Swift tests pass** afterward. Build 225 GUI repeats that exact transition: Size announces Descending and the 57.7 MB index.js appears first.

Additional native GUI checks cover name ascending/descending with a selected folder retained, Files values shown once, two-line parent locations retained in Large files, and readable column alignment. Both candidate and isolated QA packages passed strict deep signature verification. QA closed afterward; no cleanup was executed and Preview stayed running.

This is a targeted visual/accessibility and sorting review. It does not claim manual VoiceOver coverage for every flow, all locales or every possible numeric width. No new test was added for the reversible spacing/copy changes; the regression test covers the reproduced sorting behavior.
