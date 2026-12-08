# Browse during replacement of a saved scan

Prepared **0.8.179 /425** from `ba7a02c`.

An owned same-root regression reproduced the problem on build 424. The previous Browse map stayed responsive after a new scan was accepted. Space still changed cleanup selection, and the old map remained interactive while a read was held and after a failure. Its frame was already stable.

The detailed map now remembers the results revision in which it was accepted. Browse preserves its mounted map and Contents viewport when that revision is retired. The map and its old file and folder actions become read-only. Feedback uses the existing navigation slot, with an update message while reading and a local retry after failure. A successful read restores input on the same native view. An actual scan identity or root change retires pending path and finding selections and closes the previous path detail.

Native commands also carry the interaction revision separately from the layout. Changing only that revision invalidates previously opened menu actions and published accessibility buttons across Rings, Blocks and Columns. The geometry does not rebuild in this case. The mounted workspace test uses the real status acceptance path, a 503 response and a held retry. It verifies the matching location, selection reset, readonly map, update label, frame and input restoration.

## Validation

The 66 focused tests passed. The full Swift suite passed 1,064 tests with seven opt-in skips. The packaged helper passed bound scan and rescan checks with a saved identity, accepted the right catalogue observation and refused an owned replacement at the original path. Both fixture trees and the earlier saved result survived that refusal. Foreground pointer and frame pacing remain open.

Strict package signature and version checks passed. All 755 hashes across 151 earlier comparison apps matched. The idle debug build was removed after Swift tests, and the remaining build scratch was removed after package verification. Those two removals released 1,086,087,168 allocated bytes.
