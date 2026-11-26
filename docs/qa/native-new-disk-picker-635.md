# Discover a newly mounted disk in the open location picker, build 635

A newly mounted disk refreshes the locations in the open picker. Returning disks and unavailable listed sources also trigger a refresh. An already listed, healthy mount keeps its current catalog. The picker retains the displayed list during refresh and verifies the earlier selection again when its identity still matches.

The mount handler retires a catalog request and a pending selection verification before starting the replacement task. The new disk appears as a choice. Scan admission continues to require a selected, freshly verified identity.

## Verification

- The mounted AppKit regression begins with the internal disk and posts a macOS mount notification for the new disk. The updated chooser shows the new row in the same window and the footer stays anchored. Both requests are catalog reads and the pending scan action stays empty.
- A held catalog response with an earlier identity is released after a mount notification. The picker ignores that response, retains its selected source and checks its identity against the next catalog before enabling the scan action. The prior remount, replacement, unavailability and bound-scan tests pass in the same selection.
- All 46 focused tests passed. The full Swift run passed 1,062 XCTest cases and 325 Swift Testing cases, with 7 XCTest skips. Strict deep signature verification and all 5 bound-scan checks passed on the packaged helper and app.
- The signed helper listed two APFS disk images mounted in turn at the same test path. Each appeared with its own identity and disappeared when detached. The helper rejected the old identity after replacement, both fixture files remained intact, and no scan ran or was saved.
- Physical external devices and live cloud or network-provider changes remain open beyond the mounted UI and local disk-image checks.
