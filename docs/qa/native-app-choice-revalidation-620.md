# Apps selection after a recheck, build 620

Apps and Left behind preserve a checked item when the application, the measured location and its recorded relationship still match. A location that changed can still appear in the new result for individual review. It starts unchecked, and the existing status area shows how many earlier choices were cleared. The previous check remains visible and read-only while its replacement runs.

The helper derives the observation revision from the path, the already-recorded filesystem identity and metadata of the location and its ancestors. Ordinary sibling activity leaves an observation unchanged. The comparison adds no disk reads and leaves the helper's removal, protection and approval checks in place.

## Verification

- 30 Go packages pass. The walk and app-discovery race suites pass. The native filter passes 85 tests with zero failures, and the skipped integration test passes separately against the exact build 620 helper.
- The native tests replace the observation at the same path and size, change an app-data relationship, switch the application metadata revision and load a report from an older helper. Unchanged checked items survive, changed ones clear, and earlier unchecked items stay unchecked. Installed Apps keeps the same native table and scroll frame at 610 points. Left behind keeps its frame and small overlay scrollbar at 569 and 781 points in light and dark. Both panels render the selection notice.
- The signed build 620 helper returns revisions on eligible fixture locations. Adding an unrelated preference preserves the original observations. Replacing the selected preference with a different file of the same length changes its revision and preserves the cache revision. The previous approved fixture review is refused, and the original, replacement and unrelated file are checked byte for byte.
- The packaged helper passes 16 smoke checks, including exact app, preference, browser registration, container, launch agent and personal-history review, Trash and Undo in a temporary home. A 16-check series on this small fixture had a median inspection time of 43.7 ms with a range of 41.9–49.1 ms. This run provides a fixture timing sample without a baseline comparison.
- The Left behind integration test rechecks a missing app with the native store and its FSEvents owner, confirms that an unchanged preference retains its checkbox, then performs the explicit data-only Trash and byte-for-byte Undo. No global scan starts. The checked paths belong to the temporary fixture.
- Build 620 passes strict bundle signature verification. Build 619's executable, helper and bundle metadata match their pre-test hashes.

## Coverage limits

A report without revisions requires the user to choose again after a recheck. The filesystem revision compares observed metadata. It does not hash all file contents in a selected directory. The mounted panel checks cover rendered text and geometry. Foreground keyboard navigation, VoiceOver and frame timing remain open for this change.
