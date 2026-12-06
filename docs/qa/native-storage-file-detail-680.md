# File details from Storage

Build **0.8.434 /680** opens exact file details over the Storage map. **Back to Storage** or Escape returns to the same map, including its expanded state. The existing Browse entry points still say **Back to Browse** and restore their original table or chart. Opening a folder from the Storage map continues to enter Browse directly.

The file can be added to the existing cleanup draft in place. Its review uses the same selected paths, findings and saved-scan check as Browse. The workspace status bar leaves the review action in the file detail while that detail is open. Changing sections closes the detail.

## Baseline

In build 679, opened `Delivery Preview.bin` from **Largest items** in an isolated saved scan. Browse became the selected section underneath the file details. Escape showed Browse’s folder view, leaving the original Storage map behind.

## Verification

- In the signed 680 app, opened the same file from **Largest items**. Storage stayed selected and the detail showed the full path. Added the file to cleanup and saw one proposed move to Trash for exactly that path, with the final action disabled before acknowledgment. Discard returned to the file detail with its selection intact. Escape returned to **Largest items**.
- Expanded scanned folders, opened the same file from Rings, then pressed Escape. The expanded map was still active. A second Escape restored the normal Storage layout. The **Studio Archive** folder still opened Browse. Inspecting `Keep Original.bin` there and pressing Escape returned to the same folder in Browse.
- The new mounted cases exercised a long multilingual file name at the 1,200 × 740 dark landing workspace and the 1,380 × 900 light expanded workspace. They checked the same native map instance, unchanged window and map frames, keyboard focus return and zero separate folder-tree requests. The test waits for the queued AppKit focus restoration before checking the returned branch highlight.
- The bundled helper passed five bound-scan checks. The two live fixture runs preserved eight file and saved-scan fingerprints and released their helper records. No cleanup ran. The prepared app passed strict deep signature verification, and build 679’s metadata, executable and helper hashes matched.

The full run executed 1,092 XCTest cases with seven optional skips. Two PDF comparisons failed when Vision estimated different rectangles for unchanged text. All 336 Swift Testing cases passed. The two PDF tests now use exact rendered pixels of the counter prefix and page readout to check movement. Both pixel comparisons and all 55 tests in the final focused rerun passed. The PDF test changes did not require rebuilding the app.

The mounted Storage test emitted SwiftUI AttributeGraph cycle diagnostics. The signed foreground replay completed without those diagnostics in the captured application output. Physical frame pacing, VoiceOver and whole-app resource use were outside this checkpoint’s verification.
