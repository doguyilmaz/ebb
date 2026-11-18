# Browse recovery when a folder can’t open

Prepared **0.8.171 /417** from `20ff652`.

On build 416, returning a 503 from both reads for a child folder left the previous folder’s name above a generic file error. Retry was visible in List and Large files. The panel gave no destination name or way to return to the previous rows.

The error now names the destination when it differs from the current folder. Stay here returns to the current folder through ordinary navigation, which cancels the outstanding map request and restores the file view only when its own result matches. Retry still attempts the displayed destination’s file read.

The mounted regression verifies the named destination, Retry and Stay here for live List, scanned List and Large files. It exercises the return action’s navigation entry point and verifies the same table and panel bounds before failure and after recovery. Space is rejected while the earlier rows are hidden and selects the exact current folder file after recovery. All 41 focused tests passed.

The full Swift run passed 1,051 tests with seven opt-in skips. Six Go route tests passed. The prepared app passed strict signature verification, and all 715 recorded file hashes match across the 143 earlier bundles. Removing the idle owned scratch released 1,370,947,584 allocated bytes.
