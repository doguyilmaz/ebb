# Cleanup review scope during search, build 632

The confirmation footer shows how many runnable actions the current search hides. It calls out permanent deletions among those actions and places **Show all** beside the count. Clearing search restores the original list and the review still applies to its recorded targets. Kept items stay listed in the review and are excluded from the runnable count.

The mounted regression initially failed in both appearances because the confirmation footer lacked the hidden action and deletion counts. The fixture now includes twelve Trash actions, a long location with one permanent deletion, and a protected original. It checks a single matching Trash row, a matching permanent-deletion row, all Trash matches, no matches and a cleared search. The test checks that the protected original does not inflate the action count, the disclosure text fits beside **Show all**, and the confirmation controls remain anchored.

The footer uses the confirmation availability checks before offering the scope disclosure. The acknowledgement and execution use the original review, and the search controls operate on its visible rows.

All 25 focused tests passed. Light and dark AppKit captures cover presentation and search using fixture data. Foreground VoiceOver remains open.

Strict signature verification and all five packaged bound-scan checks passed. The packaged helper also passed the full native integration smoke in a disposable Demo home, including approval, Trash, exact-byte undo, partial execution, and preserved targets after discard. The build 631 app and helper executables and bundle metadata matched their recorded hashes.

The first full Swift run missed the Apps “Stopping check” text in a whole-window recognition test. Three standalone captures all showed the title. Its crop contained identical pixels across the passing and failing recognitions. The regression now checks the title inside its own region and keeps the existing table, selection and control assertions.

The revised Apps test passed three standalone runs. The final full run passed 1,056 XCTest cases and 325 Swift Testing cases with zero failures and seven opt-in skips.
