# Browse folder changes and map recovery

Prepared **0.8.170 /416** from `4348389`.

On build 415, holding the next folder’s map response left List and Large files on the previous folder with input disabled. Neither view could select a file from the destination. A 503 from the map request showed a workspace alert and left the earlier folder on screen.

The file views now request the destination immediately. A response must match the requested folder, scan, connection and active view before it can establish the displayed folder. Rows from the previous folder cannot accept input during that handoff. Once verified rows are visible, a delayed or failed map does not affect their selection. The chart views keep the current map visible and show the failed destination with an inline Retry. Retrying a failed map refresh issues a fresh map request even when an earlier map for the folder is cached.

The mounted test covers live List, scanned List without the directory capability, and Large files. It holds the map, selects the exact destination file with Space and then returns a 503 from the map request. The same native table, panel edges and selection survive the failure and retry. Each case uses one initial file request and one destination file request. Retrying the map does not repeat the file request. The chart test checks the rendered destination text and Retry, the retained map and matching panel edges through recovery.

All 45 focused tests and 1,050 tests in the full Swift run passed with seven opt-in skips in the full run. The held responses establish ordering and table stability. Physical frame-time measurement remains open.

Six Go route tests passed. The packaged helper returned matching paths and expected entries from `/tree`, `/directory`, `/children` and `/files` for an owned child folder containing a plus and accented characters. All four endpoints refused a wrong token and a path outside the scan. The four fixture hashes still matched.

Strict app signature verification passed. All 710 recorded file hashes across the 142 earlier comparison packages still match. Removing the idle owned scratch released 1,378,242,560 allocated bytes.
