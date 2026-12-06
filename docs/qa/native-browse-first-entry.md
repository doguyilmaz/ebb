# Storage and Browse first entry

Source `43b14b7`. The first Browse visit used to show “No scan yet” after a saved scan had already been selected. As the folder read completed, the mode picker moved down 16 points and the Contents panel appeared. The status location also switched from “This Mac” to the folder name. A mounted window with a held response reproduced all three states.

Browse now reserves the location header, Contents viewport, chart panel and bottom controls before the tree arrives. The saved location appears immediately and progress stays inside the chart area. The same AppKit Contents scroller survives the read. A failed first read retains its location and offers Retry in the panel. A pending read from an already visible folder retains the current chart and scroll position.

Storage and Browse share the panel bounds and the adaptive side column width. Their controls below the panel use the same row height. The page footer and structural boundaries use a consistent one-pixel rule. Browse rows keep names, exact sizes, percentages, selection and chart-linked icons. Spacing replaces the repeated underlines and small colored tracks.

The held-response regression checks the real store read, exact panel and status rule bounds, toolbar and bottom controls, and the native viewport identity. In the 1200 × 740 render, the old picker began at y = 62 before the read and y = 78 after it. Both new states begin at y = 66. Other focused checks cover first-read failure/retry, all chart modes during an in-flight folder change, long breadcrumb and row labels, both appearances and two widths. Pixel checks distinguish a shifted control from an OCR box change.

Mounted renders: [before](images/browse397-before.png), [during the first read](images/browse397-loading.png), [loaded with long names](images/browse397-contents-light.png).

Prepared **0.8.151 /397**. An isolated copy starts its packaged helper with a saved scan of 96 fixture files. The scan identity is retained, the Storage and first Browse tree reads return all 12 top-level folders, and a nested folder returns all eight files through List. The app and helper close normally and all 96 file hashes match. The host did not grant Accessibility input. The mounted test exercises the tab transition and delayed response. Physical pointer input and frame pacing remain open.

The final Swift suite passed **1,016 tests** with six optional fixture skips. Strict package signature verification passed, and all 615 artifact hashes across 123 earlier apps matched. After both test runners and the isolated app and helper exited, **1,418,264,576 allocated bytes** of owned build and QA scratch were removed. The prepared package still passed strict signature verification.
