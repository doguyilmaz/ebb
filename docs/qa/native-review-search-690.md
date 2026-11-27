# Keep the cleanup review steady while searching

Build **0.8.444 /690** uses the same pending search behavior for local cleanup, app removal, duplicates and reviews opened for a client. The shared sheet accepts a new confirmation only after it can account for everything outside the search.

| Build 689 | Build 690 | Why |
| --- | --- | --- |
| A new search in a large review temporarily returned the list to all items. | The previous rows stay in place as read-only context until the new matches arrive. | A search keeps the visible context steady and points Details to the current matches when ready. |
| The hidden-action summary was absent while the query ran, even when a prior acknowledgement allowed confirmation. | Confirmation and acknowledgement pause. The footer says **Checking hidden actions** and offers **Show all**. | The decision becomes available again alongside the full scope, including permanent deletions outside the search. |

The test mounts the real 820-point native sheet with 2,048 recorded items. It applies an initial query, waits for the hidden permanent action to appear, and replaces the query while checking the old row and footer positions. Clearing a pending query restores the full list. The regression failed on 689 and all 26 focused XCTest and two Swift Testing cases passed with the change. A separate light and dark fixture verifies the footer's hidden count and permanent-deletion note in a completed search.

The view continues using the same immutable reviewed plan. Its confirmation handler checks the current search state as well as the button. A returned match set is applied only if its query is still current. Acknowledgement continues to describe the full plan.

## Signed macOS walkthrough

Builds 689 and 690 used independent Demo homes with identical generated contents. The actual helper prepared 2,047 Trash actions and one permanent action for `Footage/Permanent Cache.mov`. In the dark 690 sheet, searching for Opening Shot showed a single file, the full 2,048-item scope and the 2,047 actions outside search, including one permanent deletion. **Show all** restored the full scope. The permanent deletion group opened the exact cache location and **No Undo in ebb** in Details. Escape returned focus to the same Details button.

Both reviews were discarded without approval or execution. After filtering, the 690 helper still reported the exact plan it had prepared. Both helpers reported zero reviews, plans and operations after Discard. The 2,048 fixture hashes and both saved scan files matched their baselines. Build 689's executable, helper and Info.plist fingerprints matched. The signed 690 package passed strict signature verification and all five packaged bound-source checks.

The foreground evidence covers the displayed search result, full-scope return, exact action and Details focus. The pending interval is verified by the mounted test. Foreground frame timing and VoiceOver speech are still open.

## Full suites

XCTest discovered 1,097 cases, skipped seven opt-in cases and recorded zero failures. All 346 Swift Testing cases passed. Go passed all 30 packages with tests using the macOS default temporary directory.

The initial Go run set `TMPDIR` under `/private/tmp` and failed 12 top-level `internal/app` tests. Their fixtures compare caller-visible paths directly with tree or scope paths, which can have the `/System/Volumes/Data/private/tmp` prefix on this Mac. The same unmodified engine passed `internal/app` in 32.09 seconds with the standard temporary directory. The signed bound-source smoke also exercised an aliased fixture root separately.
