# Homebrew versions and descriptions

Prepared **0.8.181 /427** from `5e611f9`.

Checkpoint 426 exposed a Homebrew inspector layout problem at 554 × 550 points. A long installed-version fixture wrapped to seven lines. The description filled the rest of the first viewport and its expansion control fell below the fold. The previous description button depended on a 220-character threshold while the preview depended on a four-line limit. A seven-line example shorter than the threshold could lose information in the preview.

| Before | Now | Why |
| --- | --- | --- |
| Raw version strings could consume most of the inspector. | Installed, catalog and reported app versions each occupy one line. Full versions opens a scrolling, selectable view with the exact values. | Versions can be compared at a glance and copied in full. |
| The description button used a character threshold. | The button uses the rendered preview’s actual height at the current width. It occupies the same row as the description heading and opens a selectable popover. | Short multiline and long wrapped descriptions are both accessible when clipped. The row and review footer hold their positions. |

Package review, update progress, pinning, removal, cask requirements and dependency handling continue to use the existing flows. The metadata popovers read the package already displayed by the inspector.

## Validation

77 focused Homebrew tests passed. Mounted inspector renders covered 554 and 766 points in light and dark appearances. Both version values share a baseline with ordinary metadata. Long metadata keeps the full-description control and the review footer visible. The new regression uses a seven-line description shorter than 220 characters and verifies that its full-content control appears. An ordinary description that fits has no expansion control. The existing tests cover package switching, progress and cancellation, cask review requirements and rejection before mutation.

The full Swift suite passed 1,068 tests with seven opt-in skips. Foreground popover placement, VoiceOver and operations against a real Homebrew installation remain open.

Strict app signature and version checks passed. The packaged helper passed bound scan, rescan and stale-root rejection in an owned fixture. All 765 fingerprints from 153 earlier comparison apps matched. Removing this checkpoint's test and release scratch released 1,075,228,672 allocated bytes.
