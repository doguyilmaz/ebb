# Browse folder transitions in a wide saved scan

The earlier pointer probe measured about 298 ms from clicking the Blocks region to the first changed workspace frame on a 16,800-file scan. This pass measures where the delay occurs and compares the same folder journey.

## Locate the delay

The exact 777 helper returned the destination's 250-node chart in 2.2 ms median across 30 warm loopback requests, including Python response decoding. The first destination read took 1.7 ms after reading the root. A temporary diagnostic app added timestamps to the existing desktop path and correlated them with the pointer probe's clock. The selected folder response took 2.7–3.3 ms from the Swift request to the decoded result. Its publication preceded the start of the AppKit map rebuild by 166–178 ms. Geometry, layers and accessibility elements then took about 5 ms. In Columns, a cached result still took 125–129 ms to reach the map rebuild.

A one-second main-thread sample of the exact 777 executable around the Blocks click found repeated SwiftUI accessibility focus traversal under the workspace hosting view. One display transaction accounted for 72 sampled hosting-layout stacks, including 41 under an accessibility focus-responder lookup. Sampling counts represent observed stacks. The stage trace supplies elapsed time.

## Browse Contents in its own hosting view

Build **0.8.532 /778** hosts the existing Contents scroll document separately from the workspace. This keeps the companion list's SwiftUI controls out of the workspace's SwiftUI view graph. The companion keeps its own row focus, selection and hover link. Its existing viewport anchor continues to use the folder, filter and sort.

## Paired results

The probes alternated the two signed versions on Mac14,9, macOS 26.7.1, for three measured launch pairs after a warm-up pair per fixture. Both also visited the root, changed map modes, verified hover and returned to Storage. All 120 measured steps verified their destination and preserved window geometry at the endpoints. Original files and saved scan fingerprints matched after the runs. Each owned helper exited.

| Folder entry and fixture | First changed frame, 777 → 778 (ms) | Last changed frame, 777 → 778 (ms) |
| --- | ---: | ---: |
| Blocks, 28 files | 178.0 → 120.7 | 376.6 → 332.4 |
| Columns, 28 files | 91.1 → 74.3 | 293.1 → 279.1 |
| Blocks, 16,800 files | 275.4 → 234.3 | 479.1 → 452.0 |
| Columns, 16,800 files | 154.7 → 133.3 | 355.0 → 333.2 |

| Return to parent and fixture | First changed frame, 777 → 778 (ms) |
| --- | ---: |
| Blocks, 28 files | 107.7 → 83.5 |
| Columns, 28 files | 102.7 → 78.2 |
| Blocks, 16,800 files | 133.4 → 113.4 |
| Columns, 16,800 files | 130.8 → 112.8 |

Wide Blocks first-response samples were 264.6–284.3 ms on 777 and 229.8–237.5 ms on 778. All expected hover captions still appeared. Wide Blocks hover took 12.5 → 21.8 ms median in three pairs. The folder-entry wait and the subsequent map motion remain visible, particularly on the wide fixture. These timings use synthetic pointer input and WindowServer frames. Physical display timing and sustained memory remain separate checks.

The focused run passed 110 XCTest and 40 Swift Testing cases, including exact Contents hover, linked selection, both appearances, navigation errors and held map reads. Two additional foreground 778 trials checked and cleared the exact **Sample 2399** Contents checkbox through Accessibility and returned to the root with Command-Up from both map modes. Both prepared app signatures and all seven 778 packaged-helper checks passed.

[Paired timing chart](../../dist/native/Comparisons/777-778/contents.html) · [Raw paired samples](../../dist/native/Comparisons/777-778/navigation.json) · [Stage trace](../../dist/native/Comparisons/777-778/stages.json) · [Verification summary](../../dist/native/Comparisons/777-778/verification.json)
