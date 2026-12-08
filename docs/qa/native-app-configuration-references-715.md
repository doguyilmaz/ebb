# Configuration references after app removal

Build **0.8.469 /715** adds **Check configuration references…** to a completed app bundle’s record in Removed files. The sheet names the original path, lists exact settings locations and line numbers, and reports skipped files or the result limit. The separate Trash and Put back actions remain in the receipt. [Mole source reference](https://github.com/tw93/Mole/blob/ee7be609c70a568d7bc386b1442963f47c6a33ed/lib/uninstall/config_refs.sh).

The action is explicit and local-only. The helper looks up the saved operation and checks that it records a completed app-bundle Trash action. Undo or reuse of the original path retires the check. An unavailable enclosing directory also prevents a report. The request carries the operation ID. The original path and any matching expressions come from the recorded operation and trusted filesystem aliases.

The check reads known shell startup and tool settings files in the account’s current home. It applies the existing no-follow, volume and file-identity checks before accepting text. Files with more than one hard link, unreadable or changed content, placeholders and files over 64 KiB are outside the checked set. The scanner returns up to 100 locations. Absolute paths and common home-relative spellings match at a path boundary. The result describes a textual mention, including comments. The report contains the recorded app path, matching locations and line numbers, and coverage counts.

## Compare the prepared apps

In an owned test workspace, review and Trash a fixture app with a known reference in a shell startup file. Open its saved bundle receipt in Removed files. Build 715 offers the check when it is connected to a helper with the new capability. Build 714 shows the existing receipt actions. Put the fixture back and confirm that its old receipt cannot produce a fresh report.

The source tests use an approved Trash action on a generated application bundle. They check exact matches, a similarly named sibling, home-relative paths, escaped JSON slashes, linked and oversized settings files, the result limit, local access, the missing-record response, original-path reuse and Undo. Settings and the existing operation log retain their exact bytes through the reference check.

The signed helper passed all 17 app inspection, review, Trash and Undo fixture checks with the configuration check enabled. It rejected a data-only record, returned precisely the one referenced line for the completed app removal, and rejected the old app receipt after Undo. The fixture checked the exact bytes of the settings, history and complete set of restored files, and verified there was no global scan. All 30 Go test packages, the focused race tests, strict app signature verification and six separate bound-scan and duplicate checks passed.

The mounted AppKit pass completed five XCTest and 20 Swift Testing cases. It verified feature gating, exact result lines, the skipped-file count and stable Done placement in both appearances. Replacing the connection hides the original results. Foreground presentation timing and VoiceOver remain open. This feature covers one part of the open-source Mole and Pearcleaner comparison.
