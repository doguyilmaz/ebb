# Native chart navigation and hit testing

Source `aa1d758` addresses one demonstrated navigation wait and a bounded native hit-testing cost. This does not establish that every reported chart stall or live interaction issue is resolved.

## Behavior

With a `directory-list-v1` helper, opening a folder now requests the bounded chart tree directly. The chart-side Contents list already comes from that tree. Full file browsing independently owns its `/directory` request, including small files; Large files retains its own query. Previously every graph navigation also downloaded up to 2,000 legacy children and waited for both responses before publishing the chart. Holding that unused legacy response kept an otherwise available chart from becoming usable in the controlled transport fixture.

Legacy helpers retain the paired tree/children path and their existing file list. Cache entries record whether they include legacy rows. A capability change from the newer directory API to legacy support forces the missing rows to be read, rather than presenting an empty cached file list. The paired legacy responses must identify the same folder. Existing captured-client, request ownership, cancelled/late response and cache-selection behavior remains checked.

Repeated activation of the same pending folder shares the admitted read. It does not keep cancelling and restarting that request. Navigating to another folder still retires the earlier request. The presented folder remains available until the replacement is ready.

A small **Opening folder** indicator occupies the existing control row in both regular and pane-expanded Browse charts. It adds no overlay, popup or vertical row. The mode choices retain their full intrinsic width; the pending destination can truncate while preserving its exact path in help. The existing footer opening feedback remains.

Static hit testing now checks a retained shape bounding box before testing the path, without consulting Core Animation's presentation tree. Bounds add one CGRect per region and are captured with new geometry. During path morphs, hit testing continues to use actual presentation paths. A token associated with the animation transaction returns the view to static queries after completion/removal; a late completion cannot retire a newer morph. Reduced Motion and teardown retire that token. Hover opacity/color animations do not change hit geometry.

The completion/removal policy follows Apple's [transaction completion API](https://developer.apple.com/documentation/quartzcore/catransaction/setcompletionblock(_:)). A weak callback normalizes to the main queue, checks its token and releases no new retained owner. Native shape/layer geometry and existing hover feedback stay reused. This is not a spatial index, recursive per-pointer layout or timer-based repair.

## UI review

| Before | After | Why |
| --- | --- | --- |
| A ready chart waited for an unused legacy listing on current helpers | Direct bounded tree read; full file browsing keeps its separate native list | Remove the demonstrated dependency without removing file features |
| Repeated activation could restart the pending folder read | The same target shares its admitted task | Keep user feedback and work consistent during a slow response |
| Only the workspace footer identified the pending destination | A fixed-height inline indicator in regular and expanded controls | Make a pending click visible near the action without moving the chart or list |
| The revised flexible control row could compress “Large files” | Mode choices keep their intrinsic width; pending text yields | Preserve readable controls before delivery |
| Static pointer queries consulted presentation layers for every candidate | Cached bounds/path checks; presentation paths retained during morphs | Reduce measured query work while respecting animated geometry |

## Verification

The initial two directory-capable navigation cases failed five assertions against the old path. The held-child response blocked chart publication until released. They pass after the change. Four final navigation cases cover that dependency, cache/selection behavior, capability fallback, repeated activation sharing one held tree request, and independent small-file listing. The repeated-action case includes a 150 ms inverted observation while the admitted response is held, followed by explicit task drain and exact final request counts; it is not a production latency benchmark.

The final full **debug** suite discovers 461 XCTest functions: 459 pass, with two optional integration gates skipped (real-helper observation and the earlier authored signed-architecture fixture). All 232 Swift Testing functions pass: **691 successful functions**, no failures. The source of the earlier native architecture reader did not change and its enabled fixture proof remains in the preceding checkpoint.

Across Rings, Blocks and Columns, 48 final component captures cover regular/pane-expanded presentation, 1112/1292-point widths, light/dark and ready/pending states. Actual native chart/scroll frames and chart instance/geometry-build counts remain unchanged. OCR establishes visible labels; unchanged bytes in fixed text regions verify that controls and list headings did not move. The default Storage no-scroll and persistent-navigation cases also pass. These are hidden AppKit/SwiftUI hosts, not live window/input QA.

During test development, the first layout expectation used the technical enum names instead of the visible mode labels. Subsequent OCR bounding boxes varied, including a larger inferred boundary for one unchanged label. Exact fixed-region pixel comparison and native frame checks replaced coordinate assumptions; no product layout fix was claimed from OCR noise. The actual control-label compression in the revised row was corrected and the full label is now checked.

Dense hit-query cases compare 1,320 points with the original front-to-back path result across the three chart modes. A 241-node tree yields 240/220/68 rendered regions after each mode's existing geometry filtering. Each measured mode warms 323 points, consumes 2,000 timed query results into a checksum and confirms zero geometry rebuilds. The old production implementation and revised implementation have debug observations; final production-optimized checks run separately. Timer overhead is included. Host frequency/load is not controlled. These are local synchronous query timings, not pointer-to-display, hover opacity, GPU frame, click-to-network or end-to-end app speedups.

Morph tests cover the presentation-path fallback, stale completion ownership, Reduced Motion, nonfinite points and detached input. Existing layer reuse, hover, retired accessibility action and callback-lifetime cases pass. Actual transaction frame progression, rapid live reversal, focus, trackpad behavior and whole-app leak freedom remain separate requirements.

The native CUA tool's latest observed failure remains **`Sky Computer Use native pipe startup failed`** from the preceding checkpoint. It was not repeatedly retried without an external change. No live GUI launch or alternative synthetic input was used. No Go/web/API behavior changed, and their broad suites and exact packaged-helper fixture flow are not repeated for this native-only change.

Exact measurements, hashes, package verification, final inspected images and owned-artifact cleanup are recorded in [the machine-readable evidence](native-chart-navigation.json). All features and the wider UI/branding, live interaction and reference-coverage work remain active.

## Package and cleanup

Prepared `0.8.50` /296 and the closed isolated QA copy pass strict deep signature verification. Previous `0.8.49` /295 and normal `0.8.31` /277 files retain their fingerprints and valid signatures. QA identity/environment and installer bytes are preserved. Normal, Preview and installed-service PIDs remain observed unchanged.

The prepared and normal Refined packages share a bundle identifier. For an unambiguous manual comparison, quit the old Refined app and open this exact prepared candidate. The agent did not quit, replace or relaunch the running normal app; the new UI has not been live-verified.

The release hit-test subset passes three functions. Current release median synchronous query timings are 22.084 µs (Rings), 10.083 µs (Blocks) and 6.583 µs (Columns); full measurements and debug-before/debug-after observations remain separate in the JSON. No cross-configuration speedup ratio is claimed.

After owned compilation/testing and candidate publication ended, the identity-checked build and render roots were removed: **1,505,521,664 allocated artifact bytes**, about **1.40 GiB**. Three inspected images and small logs remain. Other project compiler activity, prior comparison packages and unrelated `.agents` / `semantic-review` directories were preserved. Physical APFS free-space movement is not wholly attributable to these allocated-byte totals.
