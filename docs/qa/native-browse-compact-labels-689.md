# Browse file labels at narrow widths

Find builds 688 and 689 by number in the **Compare Apps** catalog. Compare the same scan, Blocks view and window width. The fixture had three sibling folders under Projects, each containing `Frame-01.mov`, `Frame-02.mov` and `Frame-03.mov`. The files had matching sizes across folders.

| Check | 688 | 689 |
| --- | --- | --- |
| Narrow Blocks tiles under Editorial and Visuals | The middle truncation hid the sequence numbers. | The two narrow tiles read `Fra…02.mov` and `F…03.mov`. Wider tiles show the complete name. |
| Same-named files in different folders | The chart exposed the same accessible name and size. | Each file also reports its own full path as accessibility help. The hover tooltip includes that location. |

## Selection and review

The initial signed candidate was exercised in light appearance. The final optimized 689 package repeated the same journey in dark appearance. Both selected Editorial’s `Frame-02.mov` directly from the root Blocks map. The details and unapproved review showed the full Editorial path. The helper reported exactly one Trash action. After Discard, Columns opened Delivery’s `Frame-02.mov` and offered **Add to cleanup**. The draft still counted one selection.

The helper finished both journeys with zero reviews, plans and operations. Hashes matched for all 11 generated files and both saved scan files in each journey. The 688 app executable, helper and Info.plist kept their fingerprints. The final 689 package passed strict signature verification and all five packaged bound-source checks.

## Automated coverage

All 43 XCTest and 29 Swift Testing cases in the focused run passed. The added cases verify width fitting, sequence numbers, combining characters, emoji, long extensions, tooltip and accessibility paths, and exact file actions in Blocks and Columns. With particularly narrow space or long extensions, the tile has less room for the suffix. The full name remains in the tooltip, accessibility information and details.

## Component timing and memory

The first implementation measured labels repeatedly with AppKit and raised the Blocks median folder round trip from 8.58 ms to 12.66 ms in an initial paired run. The prepared version shapes labels with Core Text and keeps at most 1,024 results per live map. Detaching the map releases those entries. An isolated text probe computed 5,200 cold label fits per run. Core Text took 345–347 ms and the original implementation took 764–814 ms.

The final comparison used Debug XCTest in the order 688, 689, 689, 688. Each process ran 600 highlight updates and 30 folder round trips per mode.

| Component sample | 688 runs | 689 runs |
| --- | --- | --- |
| Blocks round-trip median | 15.06, 8.21 ms | 8.28, 8.38 ms |
| Blocks round-trip p95 | 34.74, 9.35 ms | 9.70, 11.76 ms |
| Columns round-trip median | 5.28, 4.66 ms | 4.54, 4.85 ms |
| Peak test-process RSS | 156.8, 156.9 MiB | 158.3, 158.5 MiB |
| Test-process CPU user + system | 1.60, 1.45 s | 1.46, 1.43 s |

All highlight runs passed the zero-rebuild assertion. Blocks and Columns median highlight work stayed around 9 µs. The spread between the two 688 runs limits performance conclusions. These samples cover synchronous component work, including repeated visits at one size. Physical trackpad frame pacing, long-session app memory and spoken VoiceOver remain open.
