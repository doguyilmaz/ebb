# Identifying files in Search

November 25, 2026. Prepared app **0.8.242 /488**.

In 487, a file name appeared in the title and at the end of the absolute path underneath it. In the owned Studio Review scan, two matching PDFs in different year folders showed the same visible title and location after clipping. The full path was present in the accessibility tree, and Down followed by Return opened the second result.

Search now shows the item's containing folder relative to the scan root. The visible search scope already identifies the root. File and folder results show their recorded allocated size beside the location, in a separate column under the title. The tooltip and the native cell's accessibility help retain the exact path.

The existing location formatter is shared with Duplicates and image comparison. Paths outside the selected root retain their absolute containing folder. Task and navigation rows retain their full hint width.

Thirty-eight focused XCTest cases passed, including same-named multilingual files, full accessibility paths, disjoint metadata columns, keyboard selection, source changes, and the existing duplicate and image comparison layouts.

## Packaged comparison

- The two packages opened the same saved Studio Review scan. The 488 light and dark captures both show Client delivery 2026 beside 12.9 MB and Client delivery 2025 beside 6.4 MB, using the host's decimal formatting.
- In light appearance Down followed by Return opened the 2025 file. The full path matched the item in the cleanup review, which had one action and kept Trash disabled before acknowledgment. Discard returned to the 2025 folder and preserved the selection.
- In dark appearance Return on the first result opened the 2026 file. Closing the detail returned to the 2026 folder. The helper reported zero file operations and zero pending reviews. All 22 original fixture files matched their SHA-256 hashes.
- The packaged helper passed the isolated integration smoke. The 488 package passed strict signature verification. The 487 metadata, desktop executable and helper hashes matched.
- The full Swift run reported 901 XCTest cases with seven opt-in skips and zero failures. All 277 Swift Testing cases passed.

The comparison uses one saved local scan. VoiceOver speech and live search latency were outside this session.
