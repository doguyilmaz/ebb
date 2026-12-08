# Browse table alignment and file context

Build **0.8.451 /697** aligns the primary file name, size, count and modification date on a common baseline. The column headings follow the text edges of their cells, including AppKit's intercell spacing. The sorted column has an ebb-tinted label and directional chevron in both appearances. Native sort controls remain accessible.

An item directly inside the open folder uses one name line. A file in a descendant folder retains its relative location beneath the name. Cleanup protection messages and exact path tooltips remain available. The Finder icon labels its action on hover.

## Rendered comparison

The same minimum-width content fixture was mounted from source for 696 and 697 in light and dark appearances. It contains two identical long filenames, one in the current folder and one two levels below. The 697 render keeps the file extension readable, places the subfolder context only on the second file, and aligns numeric text with its heading. The final 697 test checks the actual painted trailing edges of Size and Files together with the shared baseline. The local comparison catalog holds both sets of renders.

All 50 focused XCTest cases passed. This includes retained rows during navigation, exact keyboard selection and context-menu ownership, and the same accessible sort control through updates. The prepared package passed strict signature verification and five packaged bound-scan smoke checks.

## Steady table work

The debug fixture holds 5,000 rows, an active row highlight and the existing accessibility controls. Each process measures the median of seven 100-update batches. After warmups, five alternating processes per version measured a median of **20.95 µs/update** on 696 and **20.81 µs/update** on 697. The per-process medians ranged from 20.43 to 21.55 µs and 20.50 to 21.21 µs respectively. This measures updates with the same file data. The console was locked during verification, so physical scrolling, pointer handling and frame timing remain open.
