# Readable storage discovery details — build 378

November 17, 2026. Source `fc0d9e2`. The location chooser previously rendered every issue except access denial as “Metadata unavailable”, including the engine's explicit `alias-not-followed` response. The Details popover also combined long full paths and explanations into one text block.

Details now separates the recorded reason from its path. Shortcut refusal, access denial and invalid location names have distinct labels; unknown reasons retain the metadata fallback. Paths remain selectable and available in full through their tooltip, with two-line middle truncation for layout. The discovery limit has a separate explanation. A single issue uses less space than a large result list; long lists keep a bounded native scroller. No discovery, file opening, scan identity, selection eligibility or removal policy changed.

## Verification

- 23 existing native functions pass: StoragePicker state/layout, ScanFeedback and ScanDetailsLayout. They cover retained refresh, stale capture rejection, unavailable choices, bounded long lists and loading/error/selection/footer stability. The final wording adjustment was subsequently compiled and rendered with the actual view.
- Eight native component renders cover shortcut-only, mixed reasons with a long path, discovery-limit-only and 80 issues, in light and dark appearance. Short content measures 420×182 points, limit-only 420×140, mixed/long content 420×413. The long scroller has a 308-point viewport over a 6,236-point document. Programmatic component scrolling reaches Provider 79 and the final limit notice.
- The offscreen long-list post-scroll image omitted the persistent heading. No application fix or full paint acceptance is inferred from that capture; packaged live scrolling and the separately tracked first-frame painting issue remain distinct gates.

## Packaged live follow-up

Prepared **0.8.132 /378** passes strict deep signature verification. A fresh isolated copy uses the existing owned SampleDisk fixtures. A temporary Dropbox symlink inside SampleDisk points to its Photos directory. The real engine reports it as an issue, not a selectable folder. Native Details displays “Shortcut not followed”, the exact fixture path and the short original-folder guidance. After the exact symlink is removed, reopening the chooser removes Details and shows the normal loaded status; the captured chooser remains 740×548 pixels in both states. No disk was selected or scanned and no removal operation was performed.

The live capture is bounded by the sheet and cuts off the popover's rightmost area. Full popover placement/readability therefore remains a live acceptance item; the full component renders separately verify text bounds. Escape from the popover also dismisses the parent chooser in this observation; assess that keyboard behavior during the remaining chooser interaction review. Long-list live scrolling is still pending. These fixtures do not establish real cloud-provider availability, offline or sync-deletion support.

Screenshots: [single shortcut](native-storage-details-shortcut-light.png), [mixed reasons](native-storage-details-mixed-dark.png), [discovery limit](native-storage-details-limit-light.png).

All six original fixture hashes and 103 prior comparison bundles remain unchanged. The exact temporary shortcut is removed, and completed build/cache/render artifacts were cleaned; [shared preservation record](native-action-colours.md#preservation-and-cleanup).
