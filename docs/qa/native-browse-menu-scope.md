# Browse file menu command scope

Prepared **0.8.172 /418** from `aaebde6`.

On build 417, menu actions remained callable after a change from Large files to List. A file present in both results could still be added to the cleanup selection by an earlier menu, and Details and Show in Finder also ran. A menu survived suspending then enabling the table again. A separate reproduction showed that Add or Remove could do the opposite of its displayed label after an intervening selection change.

Each menu command now records the displayed result and the exact operation. Receiving different rows, changing the view or suspending the table retires earlier commands. Add and Remove affect only the captured paths, and repeating one after the selection already matches it leaves the selection as-is. The table builds its path membership once per admitted result and reuses it for actions.

The regression tests invoke native AppKit menu items against authored rows and an in-memory cleanup selection. They exercise overlapping results, a suspended table, both selection directions and the valid replacement menu. The focused run passed 29 tests, including Browse navigation, table scrolling and visible size columns. The checks establish command scope and selection behavior.

The full Swift run passed 1,053 tests with seven opt-in skips. Four Go tests for cleanup approval, expiration and authorization passed. The app passed strict signature verification. All 720 recorded file hashes across the 144 earlier packages matched. Removing the idle owned scratch released 1,373,171,712 allocated bytes.
