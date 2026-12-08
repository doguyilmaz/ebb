# Commit new Blocks and Columns tiles at folder entry

The build 778 trace located the first-response cost before the AppKit map rebuild. Its paired wide Blocks run also measured a median of about 215 ms between the first and last changed frames during folder entry. The native view animated each retained shape's path and tint for 220 ms while laying out the new folder.

| Before | After | Why |
| --- | --- | --- |
| A folder entry in Blocks or Columns interpolated individually retained shapes over 220 ms. Hit testing followed their presentation paths until the morph completed. | The rectangular map commits its new shapes, labels and indexed hit targets together. | A new folder repartitions the rectangle layout. A tile can move past other final targets during independent interpolation. |
| Rings could preserve radial context during pointer folder navigation. Explicit byte weighting could animate chart geometry. | Rings still carries its radial context during pointer navigation. An in-place weighting change still supports motion. | In these cases the animation explains the relationship between rendered states. |

The regression checks both rectangular modes with motion enabled. It compares the view bounds and the reused file layer, verifies the exact hit in the new folder immediately after layout, retires the earlier action and preserves the checked file outside the folder. The Rings regression verifies separate pointer and keyboard behavior. Reduce Motion continues to settle active map animations.

The updated foreground probe also reads the desktop and helper process counters before and after each navigation route. CPU is the process CPU delta for the entire route. Physical footprint readings are endpoints, and lifetime peaks run from each process's start through the end of the route. The probe verifies both process identities before comparing counters. The existing startup and idle report still passes on an isolated empty profile.

## Signed comparison

Builds **0.8.532 /778** and **0.8.533 /779** ran on Mac14,9, macOS 26.7.1. Each fixture had a warm-up pair followed by three measured pairs with alternating order. All 120 measured actions reached their exact destination and retained the same window bounds at both endpoints. Source files and saved scan fingerprints matched. The helpers exited at the end of each run.

| Folder entry | First changed frame (ms), 778 → 779 | Last changed frame (ms), 778 → 779 | Intervals between changed frames across the three trials |
| --- | ---: | ---: | ---: |
| Blocks, 28 files | 122.4 → 121.2 | 325.2 → 121.2 | 37 → 0 |
| Columns, 28 files | 65.8 → 82.1 | 280.7 → 82.1 | 39 → 2 |
| Blocks, 16,800 files | 231.3 → 232.3 | 459.2 → 446.4 | 38 → 23 |
| Columns, 16,800 files | 128.5 → 116.6 | 327.1 → 116.6 | 36 → 0 |

The medians describe synthetic pointer events and sampled WindowServer frames. Small Columns begins about 16 ms later in this sample. Wide Blocks begins at about the same time and retains a longer tail. Its changed-frame interval count fell from 38 to 23 across the three trials. The settled tile, label and hit target are verified independently from the window signature.

A separate wide pair and its warm-up sampled the chart interior and the Contents rows independently. In both 779 launches, the sampled Contents band changed once, with the chart's first frame. The chart band then kept changing for about 200–216 ms after that first frame. In the measured pair the chart band changed in five frames on 779 and thirteen on 778. The native regression shows the rectangular folder morph is absent, so the remaining chart-area changes need their own attribution. [Band samples](../../dist/native/Comparisons/778-779/frame-bands.json) · [Settled wide Blocks in 779](../../dist/native/Comparisons/778-779/blocks-wide-779.png)

The 780 follow-up measured those later map pixels at only one level per 8-bit channel. It also identified and removed a separate toolbar update that cleared the opening text after the destination map appeared. [Frame comparison and limits](native-browse-opening-feedback-780.md).

| Fixture | Desktop route CPU (ms) | Helper route CPU (ms) | Desktop lifetime peak (MiB) | Helper lifetime peak (MiB) |
| --- | ---: | ---: | ---: | ---: |
| 28 files | 1065.1 → 1061.7 | 0.7 → 0.8 | 55.1 → 55.2 | 8.3 → 8.3 |
| 16,800 files | 1320.3 → 1300.6 | 4.6 → 4.9 | 71.6 → 71.5 | 11.7 → 11.7 |

These are medians for three short routes per build. The desktop CPU and footprint ranges overlap. The measurements cover the two application processes. The app-wide sustained lifetime and physical presentation remain separate checks.

The focused run passed 114 XCTest and 41 Swift Testing cases. Both app packages passed deep strict signature verification. The exact 779 helper passed seven bound-scan, review and duplicates cases.

[Timing comparison](../../dist/native/Comparisons/778-779/transition.html) · [Raw paired samples](../../dist/native/Comparisons/778-779/navigation.json) · [Verification summary](../../dist/native/Comparisons/778-779/verification.json)
