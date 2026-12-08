# Duplicate search scope and review choices

November 25, 2026. Build 441 keeps the displayed search location and time beside the search status, including while a new search is starting, running, stopping or reporting an error. When a search is stopped, the status says so. The controls above describe the next search. The current result stays identified as Last search.

Keeper choices, comparison picks and cached previews belong to the displayed result. The store resets them on result, folder owner or connection replacement even if the Duplicates view is absent. Progress updates for a retained result and unrelated disk-search events leave a private folder result’s choices in place. The match-list viewport and enlarged comparison preference remain available across refresh.

Review captures the keeper choices at activation and rejects a request for a result that is no longer displayed. Empty review selections stay local. The helper receives the verified result and the captured keeper paths through the existing review contract.

The focused run passed 113 XCTest cases and three Swift Testing cases. One fixture-dependent case was skipped in that run. The mounted progress test recognizes Last search alongside starting, running, stopping and stopped states while checking that the same native viewports keep their frames. Store tests exercise result replacement with the page unmounted, private owner isolation and the exact keeper sent to review. The first-frame paint investigation and physical frame pacing remain open.

The isolated signed 441 app found both identical demo movies. The user-facing Keep action switched the selected keeper to `Movies/trip.mov`. Review listed only `Desktop/old/trip copy.mov` and kept the Trash button disabled before acknowledgment. Discard returned to the comparison with its chosen keeper intact. The separate packaged-helper integration ran a private folder search and checked PNG and PDF previews, verified keeper review, exact Trash and byte-for-byte Undo without creating a disk scan. The previous 440 package matched its pre-build hashes.

The full Swift run completed with 839 XCTest cases, seven skips, zero failures and 254 passing Swift Testing cases. All 20 live demo files matched their original hashes.
