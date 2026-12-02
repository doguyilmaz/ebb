# Clean up and Apps navigation on build 865

With 128 local app bundles, Apps continued to change visibly after its library appeared. On the first visit, the median time from the sidebar action to the last material pixel change within the capture interval was **402 ms**. Returning to Apps took **308 ms** by the same measure. Clean up reached its last material change after **196 ms** on first entry and **99 ms** on return.

The route was Storage → Clean up → Apps → Storage. After one warm-up launch, three fresh launches each completed three circuits. The probe pressed the native sidebar controls through Accessibility and verified the selected section and destination content after each action. Clean up had a real finding from a generated 104 MiB npx cache. Apps had to show both the exact library count and the first generated app, Harbor 000. Storage had to show the disk usage heading. The foreground and window checks passed on all 27 measured actions. The captured window and frame rectangles stayed fixed within each action.

| Destination | First changed frame, first visit | Last changed frame, first visit | First changed frame, later visits | Last changed frame, later visits |
| --- | ---: | ---: | ---: | ---: |
| Clean up | 132 ms | 196 ms | 99 ms | 99 ms |
| Apps | 35 ms | 402 ms | 167 ms | 308 ms |
| Storage | 102 ms | 125 ms | 86 ms | 114 ms |

These are medians from three initial and six later visits per destination. A changed frame differs from its predecessor by more than 24 in at least one sampled color channel. ScreenCaptureKit delivered 937 frames across the 650 ms observation windows. A changed pixel can represent a status label, icon or chart. These timings do not establish the moment when controls accept input, internal layout stability or physical display latency.

Across three circuits per measured launch, median CPU time was 2.94 s for the desktop and 0.77 s for the helper. Median lifetime peak physical footprints were 64.4 and 12.1 MiB. The helper exited after every launch. Generated files, the 128 bundle property lists and the four saved scan files retained their hashes and modification times. A separate six-second stack sample captured native app-list creation, cell updates and teardown, plus helper filesystem calls and bundle metadata reads. It spans multiple pages and idle waits. Attribution of the Apps delay to specific work requires timing those operations separately.

The benchmark used the locally signed 0.8.619 app on a Mac14,9 running macOS 26.7.1. Its isolated copy used a temporary bundle identifier and home. Reproduce with the following command.

```sh
EBB_QA_CAPTURE_PIXEL_DELTAS=1 python3 -B scripts/native-launch-benchmark.py \
  dist/native/Prepared/0.8.619-865/ebb.app --scenario small --runs 3 \
  --navigation-cycles 3 --navigation-route review-pages
```

[Frame and process observations](../../dist/native/Comparisons/864-865/review-pages.json.gz) · [Desktop sample](../../dist/native/Comparisons/864-865/review-desktop.sample.gz) · [Helper sample](../../dist/native/Comparisons/864-865/review-helper.sample.gz)
