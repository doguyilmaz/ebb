# Browse keeps the verified file list while opening another folder

At the source revision for `0.8.419 /665`, a held-response regression hid the previous table and dropped the **Opening Archive Studio** feedback once the destination chart arrived. Live List, the scanned List on an engine without live directory reading, and Large files each failed both assertions. The opposite ordering, where files arrive before the chart, had separate coverage.

The first candidate `0.8.422 /668` retained the last folder in a view property. It passed when the workspace opened directly in a file mode. An initial foreground run still hid the table after switching from Rings to List and opening a folder. The successful final replay also changed the test relay’s event-stream timeout, so the initial foreground run cannot isolate the cause to the view property.

Build `0.8.423 /669` records the last verified folder in the file read state. A faster chart can populate its cache while the header and read-only table stay with the last verified folder. The opening feedback stays beside the view controls. When the file read succeeds, the same native table shows the destination rows and accepts input. A failure names the destination and offers **Stay here** and **Retry**. The retained presentation is scoped to the scan, connection, read revision and file source.

## Mounted verification

The regression mounts the production workspace at its 1200 × 740 pt window minimum, then switches from Rings to the file view. It measures the native table, visible row and panel edges while the file response is held. Space cannot change the draft during the hold. After release, Space adds only the destination’s exact file path, and the earlier draft remains selected. The failure regression verifies the named destination, in-panel recovery actions and disabled old rows after an error. These are native view and geometry observations at the held and settled states.

All 40 focused native tests passed on the final revision. The earlier candidate’s full run passed 1,077 XCTest cases and 334 Swift Testing cases, with seven opt-in skips.

## Prepared app replay

The strictly verified 669 desktop and its unchanged bundled helper ran against an isolated saved scan. A loopback QA relay held only the directory read for **Archive Studio** and recorded the successful chart response. It kept the event stream connected while the directory read was held.

At the default window size, the run opened Browse in Rings, switched to List and double-clicked the folder row. After the chart returned and before the directory was released, the **Review Folder** heading, **Original — İstanbul.txt**, and **Opening Archive Studio** were present together. Its row checkbox and Finder action were disabled. Releasing the request showed **Archive Studio**, **Delivery — 東京.bin**, and **Approved notes.txt**. The previous file and the opening status had cleared. The parent action returned to the original list. The three fixture files and both saved scan files matched their original SHA-256 fingerprints after quit. This replay verifies live List on the prepared app. Frame pacing and the recorded List and Large files foreground journeys remain separate checks.
