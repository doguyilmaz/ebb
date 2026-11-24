# Ebb’s first scan and product promise

November 24, 2026. **See where space goes. Decide what stays.** The first-run window uses an enlarged drawing of the original ebb mark. It shows the location before Start scan and explains that scanning leaves files in place. The location chooser opens the existing disk and folder selector. Start, walk, analysis and stop feedback stay beside the same action.

| Before | After | Why |
| --- | --- | --- |
| Centered app icon and two similarly weighted buttons | Spectrum brand mark beside a left-aligned heading, named scan location and one primary action | The first task reads in order and the app has a recognizable silhouette. |
| A generic scan-time claim on the landing page | Scan a location, explore its contents, review the exact files | The promise holds for different disks and filesystems. |
| The example amount labelled as space that could go | The amount is labelled as listed for review | An estimate is a starting point for review. |

[Light at 1200 × 740 points](images/ebb-first-run/idle-light.png) and [dark at 1200 × 740 points](images/ebb-first-run/idle-dark.png).

Fifteen focused Swift tests passed. The mounted first-scan test checks both appearances at the minimum window size. Headline and action anchors hold across scan phases. The footer and divider stay in place, and the saved dashboard appears after the first scan.

The signed 438 app opened in an isolated fixture. The location chooser could be opened and canceled, the displayed fixture location was scanned, and Storage opened with the saved result. Review files led to Cleanup, where a single item’s exact path and operation were listed. Review later saved the pending review. No action was executed.

Two issues stood out during that run. The storage summary's free-space number describes the containing disk, while the chart describes the selected folder. The first result should make that distinction more apparent. The same Remove selected files label covered permanent deletion, and Return was assigned the default confirmation. The confirmation needs to communicate the actual effect at the decision point. This pass covers the first-run hierarchy and supporting landing copy. The post-scan dashboard, trust language across all reviews and product-wide visual quality remain open.
