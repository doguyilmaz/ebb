# Browse Contents sizes each title to its actual row

Build **0.8.551 /797** fits the native Contents table to its scroll viewport. The file and folder rows use their actual title widths, including the disclosure arrow where present. A filename containing a line break keeps its second line. A single-line title uses the shorter row when it fits. The native button and tooltip retain the full accessible name and path.

The table reuses up to 1,024 measured title widths. A resize invalidates only the rows that cross their wrap threshold. Those row height changes commit without table height animation. The visible title and the height decision share one calculation for the icon, checkbox and disclosure insets.

## Verification

- The mounted regression narrows and widens the same native viewport. The table and column track its width, the medium title wraps only in the narrow view, the short title stays compact and the title with a line break keeps both lines. The focused run passed 66 XCTest and 30 Swift Testing cases, including earlier scroll restoration, selection ownership, map and Browse continuity.
- Both signed builds opened the same five-file recorded fixture. In 796 a one-line file used a tall row with a blank line and the explicit two-line file showed “Draft…”. The final 797 shows the first file on one line and both lines of the second. In the 1200 × 792 minimum window the widest name wraps, and its original checkbox still checks and clears with its exact name. Restoring 1380 × 900 gives it back the short row. The screenshot pair keeps the same wide window size and appearance.
- All seven packaged-helper checks passed. These exercise recorded source identity, exact review and discard, changed source rejection, bound duplicate selection and recovery on owned files.

[Before and after screens](../../dist/native/Comparisons/796-797/contents.html) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/796-797>)

## Timing scope

The signed 796 preflight reached every destination on the 16,800-file fixture. Its two measured wide Blocks clicks reached the first changed frame in 93.6 and 100.2 ms, with identical window bounds at both endpoints. Both paired attempts were invalidated when another application took the foreground after the initial Browse action. The change has verified geometry and interaction in the signed app. Paired navigation CPU, footprint and frame timings remain open.
