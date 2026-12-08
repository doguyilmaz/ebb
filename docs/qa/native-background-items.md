# Native background-item review

Date: 2026-11-14. Candidate: `0.7.0` / `221`. Implemented with Swift, Foundation/Darwin and AppKit; no shell recipes or reference code imported.

## Scope

The new More → Background items page reads third-party configurations from `~/Library/LaunchAgents`, `/Library/LaunchAgents` and `/Library/LaunchDaemons`. It is independent of the scan engine version. QA mode validates its isolated home through `EnginePaths` and reads only that home's LaunchAgents directory. Apple system folders and the private Background Task Management database are not enumerated. Other login items remain visible through macOS settings.

Only the label and executable name/path are retained. Arguments after the executable and environment variables are not displayed or stored in the inventory model. Parsing and file metadata work run on a Swift actor. File reads accept regular files, cap each plist at 1 MiB, verify opened identity, and refuse special files. Homebrew-style plist symlinks are supported. Directory enumeration is shallow and bounded to 2,000 candidates per location, with a five-second cooperative work budget and cancellation checks. Partial or inaccessible results are reported. A single filesystem call can still wait on the OS; this is not a hard I/O deadline.

“File found” means the configured file exists; it does not claim the service is loaded, enabled or running. Relative targets and permission errors stay unverified. A missing target can be on a disconnected disk and does not authorize automatic deletion. This screen launches no configured executable and changes no launch job. Login permissions are managed through [Apple's public Login Items settings API](https://developer.apple.com/documentation/servicemanagement/smappservice/opensystemsettingsloginitems()) on macOS 13+, with a System Preferences fallback on macOS 12. Configuration interpretation follows [Apple's launchd guide](https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingLaunchdJobs.html).

## Presentation

| Before | After | Why |
| --- | --- | --- |
| Background helpers only appeared inside individual app file lists | Separate native inventory with source and target availability | Review the system without first knowing which app owns a helper |
| No clear path to login permissions | Native System Settings handoff | macOS owns enable/disable permissions |
| Potentially long command/configuration text | Two-line rows, concise status, full location on hover/copy/Finder | Keep technical detail available without making it the main layout |
| Filtering could preserve a numeric row selection | Path-based selection; removed results clear selection | Highlight never silently moves to a different helper |

Rows use reusable AppKit table cells and small overlay scrollbars. Filters use a native segmented control with an explicit target/binding lifetime. Refresh keeps the previous inventory visible and retains search/filter state. Cmd-R requests the native inventory refresh on this page; it does not rely on an engine scan.

## Verification

- **95 release Swift tests passed**, no compiler warnings. Six new runtime fixtures cover found/missing/relative targets, QA scope, linked plists, malformed/oversized/directory/FIFO input, shallow enumeration, limits and the parent app's name for embedded helpers. Two desktop fixtures cover native selection across reorder/filter and explicit refresh/cache behavior.
- GUI: More → Background items, five then six passive fixtures, Review filter (three matches), empty search, and Cmd-R reading a newly added plist. No job was registered or executed. Active light and dark windows at 1200 points wide showed the long multilingual name/identifier without overlap; duplicate fallback identifiers and decorative accessibility announcements were removed after the first visual pass. Settings handoff stays disabled in QA so the test cannot alter real login permissions.
- 61 measured Apps ↔ Background cycles after two warmups. Client RSS samples were 493.97 MiB initially, 163.23 at cycle 11, 163.98 at 31, 179.05 at 51 and 179.44 at 61. The last ten cycles did not repeat the preceding 15 MiB increase. This is a short workload with accessibility inspection, not allocation attribution, a frame-rate measurement or evidence of zero leaks. [Raw compact measurements](native-background-memory-221.json).
- A new full QA scan completed with 305 files and ten apps, including the portable Travel Notes fixture in Downloads. Selecting it showed only its bundle and no unrelated Library targets. No cleanup was executed. QA and its owned helper were closed, and the existing Preview and installed daemon stayed running.
- Release and QA packages passed strict deep signature verification. The same Go source passed the full suite, race/vet and packaged-engine native smoke in build 219; the new inventory uses native filesystem APIs rather than adding a server endpoint.
- This is a product correctness review and bounded functional QA. It is not an independent security audit or a zero-leak certification. Live service state, unregister/removal, private login-item inventory and execution on macOS 12 remain outside this increment.

Read-only self-review covered the new file readers, QA scope, actor/MainActor ownership, selection and menu/refresh routes. No additional qualifying defect remained after the path-based selection fix and visual follow-up. The implementing agent performed this review; it is not represented as an independent reviewer.
