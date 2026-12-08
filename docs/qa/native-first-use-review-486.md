# First scan through file review

November 25, 2026. Prepared app **0.8.240 /486**.

The 485 comparison started with a fresh scan of Studio Review. Selecting Review Copy.mov inside the Project Archive map opened file details. After adding the file, the detail offered Remove from cleanup and Done. The next review action was in the workspace footer, behind the sheet.

Build 486 puts Review 1 selected in the same primary action slot as Add to cleanup. The count covers the full selection, including items picked earlier. Remove from cleanup stays available alongside it. The app closes the detail sheet before opening the existing cleanup review. A change to the selected items, scan or connection during that handoff stops the earlier draft from opening. Protected cloud items keep the protection message and cannot open a review from their detail.

## Verification

- The isolated light run opened with “See where space goes”, scanned the displayed Studio Review location, and followed Project Archive and Review Copy.mov into the file detail. Review 1 selected opened the shared review with the exact path and Move to Trash. Discard returned to the same folder and Rings mode, with the same selection. Reopening the detail allowed the file to be deselected there.
- The isolated dark run enlarged the main window with macOS Zoom and repeated the detail and review route in Blocks. The Trash confirmation stayed disabled before acknowledgment. Discard returned to the same Blocks view and selection.
- The packaged helper reported zero operations and zero pending reviews after both runs. All 22 fixture files matched their original SHA-256 hashes.
- The mounted light and dark checks measured the fixed file-sheet size, header pixels, action alignment, separation and cloud protection. The request tests checked the complete multi-item payload and refused an earlier draft after the selection, scan or connection changed. The focused run passed 23 XCTest and seven Swift Testing cases.
- The full Swift run reported 900 XCTest cases with seven opt-in skips and zero failures. All 277 Swift Testing cases passed.
- Both the 485 and 486 bundles passed strict signature verification. The saved 485 metadata, desktop executable and helper hashes matched.
- The packaged helper passed the isolated integration smoke, including review lifecycle, Trash and Undo, partial execution and duplicate verification.

The dark run began with a saved scan. First-run geometry at every window size, transition frame timing, VoiceOver speech and the distribution screenshot remain open.
