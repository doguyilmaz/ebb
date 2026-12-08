# Distinguish same-named targets in file reviews

Build **0.8.267 /513** carries the shorter folder cues from Duplicates Compare into the shared file review. It compares same-named targets with one another and with the kept copies recorded by the engine.

| Before | After | Why |
| --- | --- | --- |
| The middle of a long shared path could hide the only folder name that differs. | The review row leads with the differing directory path. Repeated folders between it and the immediate parent can collapse into an ellipsis. | Each action can be read alongside the location it affects. |
| Same-named Details buttons used the filename for their accessible names. | Details buttons for these rows include the distinguishing location. The full recorded path remains in the row's accessibility text and in Details with Copy location. | The visible row and accessible action identify the same target. |

## Regression checks

The 820-point mounted review uses two files named `Harbor Master.pdf` under deep project paths with an identical beginning and end. One is planned for Trash and one for permanent deletion. The previous layout failed to paint the differing folder label. The updated layout verifies both labels next to their own action in light and dark appearances. The focused run passed 27 XCTest cases and seven Swift Testing cases.

The location tests also cover one proposed extra compared with its kept copy, nested folders with repeated names, repeated entries for one path, a distinct filename, and a contextual app-data title that needs the leaf name in its full path.

## Signed package verification

The live 513 fixture found three identical files at separate paths from a saved scan. The review showed North Review and South Review beside their Trash actions. The two Details buttons had distinct accessible names. South Review's detail showed the exact recorded path and Copy location. Escape returned focus to that same Details button. The kept view showed the exact Source Masters path.

The helper reported one unapproved review with two Trash targets and the recorded Source Masters keeper. The acknowledgement started unchecked and the confirmation was disabled. Discard removed the review and returned to the same choice. On exit, the three files and the saved scan matched their original hashes. The helper reported zero operations and closed with the fixture app.

The full Swift run passed 929 XCTest cases and all 291 Swift Testing cases, with seven opt-in XCTest cases skipped. The packaged-helper integration suite passed. The prepared app and the isolated copy passed deep signature verification and their executable payloads matched. Build 512 retained its recorded hashes.

## Accessibility follow-up

In the live per-item detail, the original list was visually covered. Its disabled rows and heading still appeared in the macOS accessibility tree after the transition had settled. The exact detail and focused Back button were present and confirmation stayed disabled. The kept-copy view removed the old footer and action controls from the tree. Per-item detail needs the same accessibility isolation while preserving list scroll and return focus. VoiceOver reading order and physical frame timing remain open.
