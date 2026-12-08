# Chart refresh readout correction

Date: 2026-11-14. Candidate `0.7.1` / `222`.

**[P2] Clear the hover readout when geometry changes.** The native map cleared its internal highlighted index during a rebuild but did not notify the Sunburst readout or clear its tooltip. Updating the same folder after a scan could leave a removed sector's old name and byte count in the center. Leaving the chart afterward also failed to clear that text, because the internal index was already nil.

The regression test highlights `/scan/Work` (60 bytes), refreshes the same `/scan` folder with only Media remaining, and checks the external readout and tooltip. Before the fix, both assertions failed with the old Work value. Rebuilding now clears the tooltip and sends one nil hover notification after updating the native geometry/accessibility. Identical configuration and pointer-only hover still retain the existing geometry and layers.

| Before | After | Why |
| --- | --- | --- |
| A new snapshot could retain an old sector's readout | Geometry refresh clears the previous hover | Displayed text belongs to the current map |
| An app with no related files always suggested including the home folder | Factual “No related Library files were found in this scan” | A full-home scan no longer recommends repeating its own scope |

Verification: **96 release Swift tests passed**, no Swift compiler warnings. Existing hover/layer reuse, drill-down animation, hit-testing, accessibility and Escape checks still pass. The release and isolated QA bundles passed strict deep signature verification. The Go linker still emits its pre-existing duplicate `-lobjc` warning; the package build succeeds.

Native GUI on build 222: switched Browse from List to Rings, expanded inside the workspace, opened Library, restored with Escape and retained the Library path. A new full scan refreshed that same folder and kept its 42.4 MB/245-file readout; completion time updated. Apps → Travel Notes showed the corrected related-file message. No cleanup ran. QA and its owned helper were closed; Preview and the installed service were preserved.

The stale stationary-pointer scenario is reproduced by the native regression fixture. GUI checks cover the surrounding workflow, not a measured frame rate or exhaustive pointer interaction test. Read-only self-review found no further qualifying regression in this patch; it is not an independent review.
