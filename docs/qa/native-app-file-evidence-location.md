# Apps file evidence and exact locations

Prepared **0.8.183 /429** from `b6c3494`.

The earlier inspector put the file path in the same scroller as the explanation and association metadata. In a mounted 400 × 425-point inspector, a long kept-file reason pushed the path beyond the first viewport. That run reproduced both missing initial location and lost path position while scrolling.

| Before | Now | Why |
| --- | --- | --- |
| The location followed the evidence inside the scroller. | The path and Copy location action sit under the file identity. Evidence scrolls below them in both the popover and the kept-files panel. | The exact target remains available while reading how the file was found. |
| A long kept-file reason could fill the viewport. | The preview takes up to three lines. Read full reason appears when it clips and expands the complete text inline. | The kept status, reason, path and start of the evidence are all visible in the initial view. |
| Extra selection guidance followed the technical fields. | Selection guidance follows the removal effect, ahead of association metadata. | Users can read the likely effect and the selection policy before inspecting identifiers or configured programs. |

The copy action uses the exact recorded path and never changes selection or files. The original reason, effects, technical evidence, conflict path, source and measured size remain accessible. Homebrew reuses the same line-overflow measurement for its existing description control.

## Validation

178 focused tests passed with one opt-in skip. The long kept-file check mounts a native inspector, sees the exact location and initial association evidence together, and compares the path's painted position before and after scrolling to the conflicting plist. The copy action writes the full recorded path to an isolated pasteboard. Related tests cover embedded kept files, long identifiers and paths, LaunchAgent conflict evidence, browser registration, personal history and Homebrew descriptions in light and dark appearances.

The full Swift suite passed 1,069 tests with seven opt-in skips. Foreground popover interaction and VoiceOver remain open.

The packaged helper passed installed and removed-app fixture checks, including exact-scope review, reset, Trash, Undo and refusal of stale plans. Protected historical files stayed in place. Strict signature and version checks passed. All 775 fingerprints across 155 earlier comparison apps matched. Cleaning this checkpoint's test and release scratch released 1,091,268,608 allocated bytes.
