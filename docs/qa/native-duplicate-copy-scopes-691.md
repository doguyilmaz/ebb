# See which copies will stay before opening review

Build **0.8.445 /691** adds three views to the copy list in Compare. Each menu choice shows its current count. The list uses the same keeper, exclusions and match inclusion as the review button.

| Build 690 | Build 691 | Why |
| --- | --- | --- |
| All copy rows share one list. The review button counts the proposed extra copies. | **All copies**, **In review** and **Staying** show the full match, the proposed targets or the recorded copies that would stay. | Review scope can be checked directly even when a match has many copies. |
| Stepping or following a filter reveals the compared row in All copies. | A scoped list selects the exact compared row when it belongs there. The preview can stay open when the compared file is outside that list. | Browsing a list or changing its scope keeps the pair and draft intact. |
| A single scroll position belongs to the match. | Each copy view has its own scroll position. The AppKit table and preview frames stay in place. | Returning to All copies returns to the prior reading position. |

The scope also applies to the copy list opened within an enlarged image or PDF comparison. Groups remains available. Opening a new search result starts the copy list in All copies.

## Signed desktop walkthrough

The comparison used isolated saved scans containing 32 identical generated PNGs. The 690 control kept Archive 00 and excluded Archive 01, with 30 unapproved Trash targets. In the 691 dark window, **Staying** displayed exactly those two copies and **In review** displayed exactly 30 rows. The comparison continued to show the excluded Archive 01 while its row was outside In review.

Clearing Archive 31's Review checkbox while In review was open reduced its row count and the Review button to 29. The enlarged comparison kept the Staying scope. The real helper returned 29 exact proposed Trash paths and three separate staying paths for Archive 00, 01 and 31. The review showed all three full paths before Discard. No action was approved or run. The hashes of the 32 fixture files and both saved scan files matched, with no pending plans, reviews or operations and no fixture Trash.

The final signed package repeated scope selection and expansion in a fresh light window. **Show copies** opened the active one-row Staying list. It passed strict signature verification and all five packaged bound-source checks. The 690 bundle metadata and both binaries matched their original hashes.

## Layout and large lists

The mounted regression checks both appearances and a 952-point compact comparison. Switching scopes keeps the native outline and its frame, restores the scroll position per view, and uses the displayed index for navigation. Excluding the compared row clears its list selection, and the comparison remains open. Skipping the whole match leaves no rows in In review and keeps all copies in Staying. The 760-point enlarged photo fixture verifies the active scope, preview control, match inclusion and copy navigation fit on one line.

The duplicate-focused run passed 170 XCTest and three Swift Testing cases. The one opt-in XCTest separately passed with the final bundled helper. It verifies independent folder discovery, guarded PNG and PDF previews, exact keeper review and byte-for-byte Trash/Undo on generated files without creating a global scan.

A 2,000-copy AppKit test verifies 1,499 and 501 exact rows in the filtered views, confirms offscreen rows remain virtual, and refuses an action from a row that was removed with the earlier scope. Across five isolated Debug XCTest runs, the entire case took 167–212 ms. CPU was 0.21–0.22 s and peak RSS was 82.2–82.5 MiB for the test process, including the runner. These samples cover the component fixture. Physical input, compositor frames and spoken VoiceOver remain open.
