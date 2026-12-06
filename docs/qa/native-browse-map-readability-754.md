# Distinguish busy Blocks and Columns maps

Build **0.8.507 /753** reused four folder tints across eight sibling groups in the owned Studio Archive fixture. The matching file tiles repeated those colors. In Columns, a 19-point file lane had room for a 12-point label, but its vertical inset made the text area too short to draw it.

Build **0.8.508 /754** keeps the first four nested accents and extends the cycle to twelve with the existing palette. Nested tiles keep their branch relationship. Columns reserves less vertical padding in the thinnest lanes, leaving enough room for the existing compact name and size labels when the available space permits. The tile and hit-test shapes keep their byte proportions. The two focused regressions reproduced four colors instead of eight and a missing compact file name before the respective fixes.

## Resolve the exact action from the existing index

Pointer, keyboard, menu and accessibility actions now carry the same path, node ID and kind used by the existing hover index. The map checks the action's generation and resolves the exact item from that index. This avoids rebuilding and comparing path keys across the regions for each action. The retired-menu and accessibility regressions still verify refusal of old actions.

The same Debug fixture sampled 2,000 synchronous actions per mode. This includes item resolution and the call to the injected action. The samples exclude pointer delivery, IO, map transitions and display frames.

| Mode | Build 753 p95 | Build 754 p95 |
| --- | ---: | ---: |
| Rings | 94.38 µs | 1.00 µs |
| Blocks | 88.79 µs | 0.92 µs |
| Columns | 28.21 µs | 1.00 µs |

[Action chart](../../dist/native/Comparisons/753-754/map-action.html) · [Raw component timings](../../dist/native/Comparisons/753-754/component-timing.json)

The focused run passed 43 XCTest and 31 Swift Testing cases. It covers both appearances, color affinity, age-color restoration, compact-label bounds, contrast, map action retirement, and the measured navigation handoff to Contents.

The full Swift package run passed 1,171 XCTest and 356 Swift Testing cases. Seven opt-in XCTest cases were skipped. They require a visible-popover flag, an authored signed universal binary, or the separate owned-helper integration fixtures.

## Prepared package and foreground replay

Both prepared builds opened the same 25-file scan in isolated profiles, displayed Blocks and Columns, opened `Projects/Audio` directly from its Columns region, and returned to `Projects` using the parent control. Build 753 entered the region through Accessibility. Build 754 entered it with a synthetic pointer click on the visible AppKit region. Both runs preserved every input and the saved scan byte for byte, with zero reviews or operations. Strict signature verification passed for the prepared 754 app. Its bundled helper passed all seven bound-scan, duplicates and review checks, including preserving every fixture file after discarding a mixed review.

The dedicated synthetic hover did not update the caption in this foreground replay. Mounted tests cover hover and exact item resolution. Physical trackpad input, frame pacing and release resource use remain open.

[Foreground comparison](../../dist/native/Comparisons/753-754/map-comparison.html) · [Live verification results](../../dist/native/Comparisons/753-754/live-checks.json)

## Isolated startup and idle resources

Each prepared build ran three measured launches after one warmup on the same Mac14,9 with macOS 26.7.1 on AC power. The launches alternated order and opened the same 28-file saved scan with warm OS caches. Startup times use in-process application milestones. Idle resources came from a five-second sample after the startup settle period, without Accessibility polling.

| Median measurement | Build 753 | Build 754 |
| --- | ---: | ---: |
| Workspace mounted | 397.6 ms | 415.5 ms |
| Folder map mounted | 514.9 ms | 548.6 ms |
| Desktop CPU time / RSS / physical footprint | 12.4 ms / 113.9 MiB / 37.8 MiB | 12.9 ms / 113.8 MiB / 37.8 MiB |
| Helper CPU time / RSS / physical footprint | 1.9 ms / 22.1 MiB / 7.9 MiB | 0.8 ms / 22.4 MiB / 8.3 MiB |

The launch ranges overlap. This small sample shows no dependable change in opening time. The helper exited after each run, and the source and saved scan fingerprints matched. A macOS notification window overlapped the app in the separate foreground trial, so that probe aborted before input. Sustained resource use, physical trackpad replay and display frame intervals remain open.

[Raw samples and resource distributions](../../dist/native/Comparisons/753-754/startup-idle-resources.json)
