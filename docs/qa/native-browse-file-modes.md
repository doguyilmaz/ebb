# Browse file views and delayed chart reads

Build **0.8.165 /411** packages source `f2e527e`. Build **0.8.166 /412** adds the file-row refinement and the first-scan measurement correction from `d570f5c`.

Switching from List to Large files moved the panel’s top edge from **114 to 150 points** in 1200 × 740 and 1380 × 900 mounted windows. The file filters now sit inside the panel. Rings, Blocks, Columns, List and Large files share the same outer edges and status divider. List and Large files retain the same AppKit table when changing modes. Column headings stay visible while reading, and their inset divider uses the workspace’s one-pixel rule. Rendered samples show the column, panel and workspace dividers using the same color in light and dark.

The first saved-folder List mounted its rows but disabled them for the duration of a held chart read. The table now follows the matching directory response. In the regression, Space includes an exact fixture row in cleanup selection while the chart still waits. A verified empty directory stays empty when that chart read returns 503. If navigation targets a different folder, the previous rows remain visible and inactive until the new context arrives. The mounted native view survives the read.

List and Large files now show the share of the displayed allocated bytes as a quiet percentage under each exact size. The accessible label and tooltip explain the denominator. Zero-allocation sets omit the share, and reused cells clear it when it does not apply.

The 411 full Swift run reported a two-point change in the OCR box for the first-scan heading during Stop. Checking the heading’s painted top and leading edges in a fixed region verifies that the heading stays in place. The first-scan test uses those anchors and continues to compare exact footer-divider pixels.

Both packaged helpers restarted from a saved scan of 96 authored files. Storage and Browse returned 12 root folders, List returned all eight files in a nested folder, name filtering found the exact file, and Large files returned the three qualifying files. The saved scan identity and all 96 hashes matched after both runs. For 412, the second helper start reached the ready endpoint in 24 ms. Concurrent first Browse chart and directory requests took 1.13 and 1.50 ms in that small fixture.

The final Swift run passed **1,037 tests** with seven optional XCTest skips. All 30 Go packages, Go vet, the focused directory/tree race check, web typecheck and 80 web tests passed. Strict signature verification passed for 411 and 412. All 690 checked hashes from 138 earlier app bundles match, including 411. Removing the idle, ownership-checked scratch directory released 1,660,157,952 allocated bytes.

The delayed-response and keyboard checks exercise the mounted native workspace. Foreground pointer gestures, VoiceOver speech and physical frame pacing remain open.
