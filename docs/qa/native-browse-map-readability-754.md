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

The final run passed 43 XCTest and 31 Swift Testing cases. The suite includes both appearances, color affinity, age-color restoration, compact-label bounds, contrast, map action retirement, and the measured navigation handoff to Contents.

## Prepared package and foreground replay

Both prepared builds opened the same 25-file scan in isolated profiles, displayed Blocks and Columns, opened `Projects/Audio` directly from its Columns region, and returned to `Projects` using the parent control. Build 753 entered the region through Accessibility. Build 754 entered it with a synthetic pointer click on the visible AppKit region. Both runs preserved every input and the saved scan byte for byte, with zero reviews or operations. Strict signature verification passed for the prepared 754 app. Its bundled helper passed all seven bound-scan, duplicates and review checks, including preserving every fixture file after discarding a mixed review.

The dedicated synthetic hover did not update the caption in this foreground replay. Mounted tests cover hover and exact item resolution. Physical trackpad input, frame pacing and release resource use remain open.

[Foreground comparison](../../dist/native/Comparisons/753-754/map-comparison.html) · [Live verification results](../../dist/native/Comparisons/753-754/live-checks.json)
