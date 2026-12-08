# Browse file details and cleanup review

Build **0.8.650 (896)** ties a requested file review to the checked draft and the file information the user saw. File details, the Browse footer and the window status bar use the same ownership check. If the engine returns a plan after its file evidence changed, ebb discards it. Users who still have that selection open see a message and can request a fresh review with their checkmarks intact.

## Reproduction and controls

Two tests held the plan response and changed the state before releasing it. In 895 the old plan opened when a file was unchecked and checked again in its detail pane. It also opened after file protection information was invalidated with the same scan and paths, both from the detail pane and from the workspace. The fixed tests verify the discard request and the empty pending queue. A retry with current information opens a new plan exactly once. None of these workflows approves a plan or executes file operations.

A mounted Browse test opened an online-only folder, then supplied an updated saved record for the same path. The earlier pane still painted **Online only**. The updated pane shows **Saved scan · Recorded details**, without reading contents or requesting live details. Escape restores the selected row and keyboard focus in the same table. The test checks the table viewport, window bounds and the separate cleanup checkmark. A second identity test distinguishes canonically equivalent paths with different UTF-8 spellings in the detail presenter.

## Native performance checks

The prepared app ran three circuits from Storage through Clean up and Apps and back to Storage. Two measured launches followed one warm-up launch, using the same 29 fixture files, 128 synthetic app entries and two saved snapshots. The six observations per destination gave median times from accessibility press to first visible content change of 100 ms for Clean up, 107 ms for Apps and 84 ms for Storage. All destinations were verified and the window bounds stayed fixed. Over three circuits the median desktop CPU time was 2.83 s, with a 65.9 MiB median physical footprint. The helper used 0.57 s of CPU and 11.8 MiB. These short runs measure navigation with warm operating-system caches. Long-session growth, physical frame pacing and the cost of a user's actual app library remain open. [Raw navigation and resource samples](../../dist/native/Comparisons/895-896/navigation.json).

The AppKit list fixtures realized six app tiles from 1,000 applications and six visible match rows from 16,384 duplicate groups. The Browse fixture kept fewer than 45 row views for 5,000 files. First mount, remount with an unchanged inventory, and mount with a changed protection flag took 60, 19 and 57 ms respectively in a debug test process. Each step checked the displayed order and protection. These numbers include native table layout.

Verification passed for 65 file-detail, cleanup and review lifecycle tests, 53 list and virtualization tests, and six engine tests covering saved scan identity, protection rules and cloud roots.
