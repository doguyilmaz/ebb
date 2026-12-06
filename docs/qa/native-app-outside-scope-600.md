# Why a location stays during app removal

Build **0.8.354 / 600** groups the final app review’s excluded locations under **Kept by ebb** and **Not selected**. An earlier review or an unfamiliar status appears under **Other recorded locations** with its original reason. The group count sits beside its heading. The search accepts a full or partial path or a recorded reason, and the count shows how many recorded locations match.

Rows show the full path, reason and Copy location action. Icons have a common width so paths align across sections. The app review keeps the existing Back to items and Escape routes. Search only reads the review’s recorded evidence. Approval and execution still use the plan items and the current inspection proof.

The mounted AppKit regression uses 84 locations at 720 points in light and dark. It covers a shared location, two files with the same name, an unchecked location, an earlier recorded reason, unrecognized status, path and reason queries, and the no-match state. The search field keeps its geometry across these changes. The app review tests also exercise the standard 820-point panel and single-item scope. Component rendering and search are verified. Spoken VoiceOver and end-to-end window interaction are separate checks.

The signed bundled helper’s owned installed-app and absent-app fixtures passed. The installed-app fixture checks the exact selected targets, the unchecked app, the protected shared paths and their reasons, review reopen, refusal of stale details, Trash and byte-for-byte Undo. The absent-app fixture checks historical review and restoration. Both clean up their fixture files after the helper exits.

The serial Swift suite before the final icon alignment and accessibility label changes completed 1,026 XCTest entries with seven skips and zero failures. All 317 Swift Testing cases passed. The final UI passed 53 focused XCTest cases and one Swift Testing case, including the retained-copy panel used by Duplicates. The serial Go suite, app-review race checks, `go vet`, TypeScript type checking and 91 web tests passed. The final bundled helper's SHA-256 matches the executable used in both fixtures.

The prepared 600 app passed strict signature verification. The 599 executable, helper and Info.plist matched their pre-build hashes. This session's inactive build products, fixture workspace, web dependencies and renders occupied 2,441,150,464 allocated bytes before removal.
