# Keep the same file in view while resizing Browse Contents

Build **0.8.572 /818**. Resizing the Contents column can wrap or unwrap many filenames at once. The old list kept its absolute scroll position and the file being read moved out of view. The new list captures the top row and its offset before AppKit changes row heights. The viewport restores that row after layout, within the available scroll range. A pending folder or search restoration keeps priority.

The mounted AppKit regression uses 249 long filenames and starts 12 points into row 121. It narrows the same window from 520 to 292 points and returns to 520. On the earlier code the narrow viewport stayed at 8,172 instead of moving to 10,572, a 2,400-point jump relative to the file. The corrected viewport tracks the same file in both directions within one point. The focused run passed 59 XCTest and 30 Swift Testing cases covering Browse, chart interaction and file-table behavior.

The full Swift run reported 1,246 XCTest cases with eight conditional skips and zero failures. All 374 Swift Testing cases passed. The prepared app passed strict signature verification and all seven packaged-helper checks on owned fixtures. The [Finder comparison](<../../dist/Compare Apps/05 Önce ve sonra/817-818>) opens both prepared versions.

The mounted replay checks the settled scroll geometry. Physical drag timing, compositor frame pacing and CPU cost while resizing remain open.
