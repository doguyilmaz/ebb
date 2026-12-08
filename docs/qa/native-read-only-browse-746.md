# Show read-only protection before cleanup review

Build **0.8.500 /746** identifies files on read-only volumes when Browse lists them, draws them in the map or opens their details. The native list, context menu and detail show **Read-only disk**. The item remains available to inspect or reveal. A selection carried over from an earlier result can still be removed from the draft. In Clean up, a protected finding location contributes no reviewable bytes.

The helper reads the current mount table once per relevant response. It uses the most specific mount so a writable mount nested inside a read-only volume can still be selected. The lookup does not need to open each file. The live checks in review preparation and execution still verify the resolved disk independently.

## Compare 745 and 746

Mount a disposable APFS image read-only, select a folder on it and run a scan. In **Browse**, open the file list or any of the three map modes and inspect a file. In 745 the file can enter the selection, and the review marks it as kept. In 746 Browse explains why the file stays in place. The same reason appears next to matching locations in **Clean up**. Repeating the test with the image mounted read-write makes the file selectable.

Thirty-two focused Swift tests passed, including an AppKit row, its context menu, keyboard selection, file details, all three chart modes and the Cleanup workspace. The complete Go suite and race checks for app, server, clean and volume passed. The volume tests also cross-compiled for Linux arm64. The nested mount and firmlink paths use a synthetic topology.

Both prepared packages passed strict local signature verification. A paired packaged-helper replay used the same APFS image in read-only and writable mode. In 746, saved children, the chart tree, the live directory, Large files, file details and search all reported the read-only flag only in read-only mode. The matched Clean up finding was kept with zero reviewable bytes. Both builds still kept the file at plan preparation when the mount was read-only, and both proposed the action when it was writable. No plan was executed and the file's SHA-256 matched throughout. Six additional packaged checks passed for selected locations, scan/rescan, folder replacement, recovery and exact duplicates.

On the same arm64 Mac running macOS 26.7.1 on AC power, 32 alternating pairs read a 512-entry directory over the local API after a warmup. The median was 2.782 ms in 745 and 2.690 ms in 746. The median paired difference was −0.006 ms. These timings cover the live list response. The native render, physical external media and live cloud providers were outside this benchmark. [Raw checks and timing samples](../../dist/native/Comparisons/745-746/read-only-browse.json).
