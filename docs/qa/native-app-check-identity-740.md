# Bind an Apps Library check to the listed application

Build **0.8.494 /740** includes the catalogue metadata revision in an installed-app check when that revision is available. The helper reads the selected bundle and stops a mismatched request before opening the catalogue and related-file walk. The desktop also verifies the returned report before creating its file tree. A version mismatch can signal a change when a legacy catalogue supplies a version without a revision. A matching check still uses the helper’s established removal and file proofs.

When the app has changed, the Library marks the row and the detail offers **Refresh library**. The previous file list and removal selection are cleared. Refreshing a changed entry starts a separate check against the current catalogue app. A confirmed catalogue change also resets the old detail’s filter and evidence controls.

The list, grid and detail continue to display cached icons synchronously for the same path, bundle ID and revision. A new key shows the title’s initial until its icon is ready. Cancellation prevents an old read from overwriting the new display.

For the manual comparison, use a sandboxed app fixture. List Archive Studio and replace the fixture’s `Info.plist` at the same location with Render Studio metadata while keeping the version the same. Then start the old listing’s file check. Compare the earlier and latest packages with the same starting profile and file fixture. The automated isolated helper probe controls the catalogue and check order directly. [Native recovery captures](../../dist/native/Comparisons/739-740/apps.html).

## Verification

In the packaged helper probe, 739 reported Render Studio as ready when the request still carried Archive Studio’s catalogue observation. On 740 the same request returned `app-inspection-catalogue-changed` without a report or file-walk progress. A fresh catalogue observation opened Render Studio’s report and identified its cache. All 512 cache files and the post-replacement bundle metadata remained byte-identical through the checks. Neither run produced a disk scan. One local probe measured 22.89 ms for the old request, 1.32 ms for the 740 refusal and 15.39 ms for the 740 current-app check. These are single-request observations with a small fixture.

The Apps selection passed 165 XCTest cases and 34 Swift Testing cases. The separately gated Left behind integration passed against the signed helper. The full app-inspection probe passed 17 checks including configuration references, reset, Trash and Undo. The 30 Go packages with tests passed, along with the focused Go race checks. The package passed strict signature verification. The recovery screenshots use mounted native detail views at 720 × 610 points in light and dark. This round exercised the local fixture and did not sample a foreground Library session.
