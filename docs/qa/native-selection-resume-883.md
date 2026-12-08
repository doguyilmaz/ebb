# Returning to a deferred cleanup review

In build 882, selecting one file in Browse, preparing its cleanup, choosing **Review later**, and opening the selection again produced two pending reviews. The window and the local review service both showed the second record. In build 883 the footer offers **Resume review…** for that draft. The same action is available from file details, Storage, and the workspace selection control.

The app binds the prepared review to the connection, scan, result revision, checked selection revision, and any selected suggestions’ current read. Resuming reads the original review from the engine and compares its full contents and pending state before showing it. The confirmation checkbox starts clear each time. Changing the selection, even by unchecking and rechecking the same file, prepares a fresh review. Closing or leaving a view while the read is pending cannot open a sheet from the earlier view. A later queue refresh retires a missing review. A refresh already in flight when the engine creates the plan can return an older list, so the app keeps the newly created entry in that response.

The same fixture exposed a 110-point text cap on Rings. **Campaign Export.mov** appeared shortened even though its sector occupied the entire ring. The label now uses the sector’s angle, radius, and thickness. The layer truncates long filenames through the middle, keeping the extension visible when space permits. The geometry regression checks the rotated label corners against the actual sector outline at three map sizes, including a dense multi-level tree.

## Window replay

The signed 882 and 883 packages ran in independent generated homes. Each scanned three files, including two different files named **Campaign Export.mov**. The 18 MiB copy was in **Project Archive** and the 5 MiB copy in **Media Library**. The test opened the largest folder from Storage and selected its file in Browse. The plan contained the full path of that exact copy.

The 883 replay checked the acknowledgement, chose **Review later**, returned from file details to Browse and resumed the saved review. The service returned the same plan ID and payload, and the move button was disabled until a new acknowledgement. Unchecking and rechecking the file created an independent review with a different ID. Discarding it preserved the original pending review, the open folder and the checked file. File digests, inodes, modification times and both saved scan files were verified after the round trip. The test never invoked the move action.

The final executable completed this journey four times, in light and dark at requested window sizes of 1200 × 792 and 1380 × 900 points. The focused suite passed 83 XCTest cases and 42 Swift Testing cases, including held requests, confirmation, execution, hover and map geometry. [Window comparison](../../dist/native/Comparisons/882-883/journey.html)

## Repeated opening

Each build started with one deferred review. Eight additional open-and-defer cycles left nine pending reviews on 882 and one on 883. Across the eight cycles, the helper consumed 13.2 ms of CPU on 882 and 2.1 ms on 883. Its recorded wakeups fell from 369 to 78. Desktop CPU was 2.80 and 2.65 seconds respectively. The desktop physical footprint four seconds after the route was 54.9 and 55.1 MiB. One run per build used accessibility automation and a three-file fixture. The samples describe this route only. Display frame pacing and long-session memory growth require separate measurements. [Raw measurements](../../dist/native/Comparisons/882-883/measurements.json)
