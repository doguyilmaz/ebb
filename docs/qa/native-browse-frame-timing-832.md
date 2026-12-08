# Browse frame timing by input path

Signed builds **0.8.576 / 822** and **0.8.586 / 832** ran on the same Mac with a generated 16,800-file saved scan. The revised ScreenCaptureKit probe records WindowServer display time, callback arrival and capture geometry per frame. A material change in this report means at least one pixel in the sampled workspace changed by more than 24 in an 8-bit color channel. The probe checks the destination separately. The chart and raw data distinguish these changes from the full sequence of captured frame timestamps. [Apple frame timing documentation](https://developer.apple.com/documentation/screencapturekit/scstreamframeinfo/displaytime).

## Storage to Browse

Four isolated 832 launches ran eight Storage–Browse round trips each. The pointer control locates sidebar targets by recognizing the initial screenshot and sends Quartz events without querying Accessibility. The alternate control resolves the same sidebar controls before timing their Accessibility press. Both verify the visible destination through image recognition after the capture interval. The timing runs exclude allocation logging and leak collection.

| Input and visit | First material change, median and range | Last material change, median |
| --- | ---: | ---: |
| Pointer, first Browse | 168.3 ms (164.9–171.7) | 212.1 ms |
| Accessibility, first Browse | 146.2 ms (133.1–159.3) | 196.9 ms |
| Pointer, later Browse | 105.8 ms (94.1–123.7) | 105.8 ms |
| Accessibility, later Browse | 114.0 ms (99.9–135.8) | 114.0 ms |
| Pointer, later Storage | 77.6 ms (64.4–102.1) | 77.6 ms |

There were two independent first visits per input method and fourteen later visits. All 64 foreground actions reached the expected destination. The 1,512 captured frames include both geometry rectangles. Neither rectangle changed within an action. Capture delivery was 0.47 ms at the median. The pointer-only result establishes that the Browse delay persists without Accessibility observation. The two first-visit groups are too small to infer a stable difference between input methods.

The two pointer routes used 1.59 and 1.69 s desktop CPU across 16 measured actions and settling per route, peaking at 56.84 and 54.99 MiB physical footprint including startup. The Accessibility routes used 1.84 and 1.89 s, with 55.45 and 55.53 MiB lifetime peaks. Those counters describe the selected test paths and their waiting/verification intervals.

## Blocks and Columns

After a warmup per build, three alternating 822–832 pairs completed 60 verified foreground actions. The ten-step route uses pointer hover and clicks on the charts, and Accessibility presses on sidebar and mode controls.

| First material change | 822 median and range | 832 median and range |
| --- | ---: | ---: |
| Browse entry | 141.7 ms (141.4–165.9) | 159.0 ms (144.4–164.0) |
| Blocks hover | 17.4 ms (14.2–24.7) | 24.0 ms (15.4–26.8) |
| Blocks folder | 115.6 ms (99.2–116.1) | 114.3 ms (104.9–117.9) |
| Blocks parent | 78.0 ms (66.2–82.3) | 73.3 ms (66.5–83.1) |
| Columns hover | 18.8 ms (15.9–25.0) | 12.4 ms (9.2–12.6) |
| Columns folder | 64.9 ms (62.9–66.9) | 63.4 ms (62.2–64.8) |
| Columns parent | 65.7 ms (65.6–81.6) | 76.4 ms (66.4–78.7) |

Both builds showed a single material change for the measured folder and parent actions. Some sampled signatures continued to change for over 300 ms from input. Every later pixel difference on the measured Blocks folder/parent and Columns parent actions was at most one channel value. Both builds showed two material changes on initial Browse entry. All 1,550 captured frames have both geometry rectangles, with no changes within any action. Callback delivery was 0.40 ms at the median.

The ten-action route used median desktop CPU of 1.25 s on 822 and 1.30 s on 832. The ranges overlap. The helper used 4.34 and 4.68 ms. Median lifetime physical footprint was 55.17 and 55.00 MiB for the desktop and 12.08 and 12.16 MiB for the helper.

## Attribution and limits

A separate 20-second sample of the 832 chart workload collected 3,547 main-thread samples. Of those, 3,068 were waiting in the run loop's Mach receive, and one Accessibility attribute retrieval path accounted for 142. SwiftUI layout appears on the active stacks. The sample includes idle waits and Accessibility verification, so it cannot assign an individual transition's delay to a particular stack. The pointer control identifies the first Browse mount and its later material update as priorities for finer app-side timing.

Both workflows confirmed that the saved fixtures retained their fingerprints and that all owned helpers stopped. The measured window rectangles and sparse frame content cover the verified routes. Screen scan-out, frames unavailable to ScreenCaptureKit, Rings drill-in, active resize, scroll pacing and long-run allocation ownership remain open.

The original allocation path passed a pointer, Accessibility tree and idle smoke. Its tree read found 14 Browse branches and 12 Storage branches. A separate small-fixture navigation smoke passed with the pixel diagnostic disabled.

```sh
rtk proxy python3 -B scripts/native-map-allocation-benchmark.py dist/native/Prepared/0.8.586-832/ebb.app --timing-only
rtk proxy env EBB_QA_CAPTURE_PIXEL_DELTAS=1 python3 -B scripts/native-launch-benchmark.py \
  'dist/Compare Apps/05 Önce ve sonra/822-832/Önce · Native - 0.8.576 (822).app' \
  --against dist/native/Prepared/0.8.586-832/ebb.app --runs 3 --scenario wide --navigation-cycles 1 --navigation-route browse-pointer
```

[Timing charts](../../dist/native/Comparisons/822-832/browse-timing.html) · [Pointer/Accessibility data](../../dist/native/Comparisons/822-832/pointer-control.json) · [Chart comparison data](../../dist/native/Comparisons/822-832/paired.json) · [Main-thread sample](../../dist/native/Comparisons/822-832/desktop.sample.txt.gz)
