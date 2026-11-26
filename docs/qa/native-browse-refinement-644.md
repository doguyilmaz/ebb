# Plotting detail in the current Browse folder

Storage can supply a ready view of the saved root to the first Browse frame. Browse uses its own more detailed read and retains the mounted native map and viewport while that read is pending. The detailed result can reuse an existing layer even as new branches and labels become available.

| Before | After | Why |
| --- | --- | --- |
| The detailed read of the same folder started the 220 ms folder path animation on each reused layer. | New geometry, labels and action targets commit together on the existing map. | Arriving data should settle the current view. Motion can continue to communicate a user changing folders or byte weighting. |
| Both real pointer navigation and map refinement used the same in-flight hit-testing path. | Pointer navigation still tests the animated paths. Refinement uses the new geometry as soon as the map lays it out. | The hit target corresponds to the visible map, and callbacks tied to the previous geometry still expire. |

The new regression mounts a shallow root, then applies the detailed result of the same folder with Reduce Motion disabled. Before the change, Rings, Blocks and Columns each created both a path morph token and path animations. The fixture also checks that the existing branch layer is reused, the deeper file is present and changing byte weighting can still animate. The earlier mounted Browse admission fixture covers the same window and viewport while holding the detailed engine response.

The packaged 643 helper returned equal 64-node maps for the 28-file fixture. On the 16,800-file fixture it returned 100 nodes to Storage and 250 to Browse. Both maps reached two levels below the root. The top-level branches and their order matched.

## Prepared 643 and 644 comparison

The same Mac14,9 ran macOS 26.7.1 at 60 Hz with Reduce Motion disabled. Five alternating launch pairs followed one warmup pair for each fixture. The [window probe](native-navigation-643.md) used two Storage → Browse → Storage round trips per launch. All 80 measured actions verified the destination, kept the same logical 1380 × 900 frame and found ebb in the foreground at both endpoints. The generated files and saved scans at the start and end matched. Each owned helper quit and removed its server record.

| Measure | Build 643 median (range) | Build 644 median (range) |
| --- | ---: | ---: |
| Small, first Browse, first and last changed frame | 219.9 ms (210.0–228.1) | 227.3 ms (216.4–232.7) |
| Wide, first Browse, first changed frame | 227.1 ms (209.3–236.1) | 217.1 ms (207.5–231.2) |
| Wide, first Browse, last changed frame | 492.8 ms (475.9–517.0) | 281.4 ms (258.2–294.7) |
| Wide, repeat Browse, first and last changed frame | 169.2 ms (157.7–180.9) | 178.9 ms (169.8–198.7) |

The last visual change on first entry to the wide fixture came 189.4–235.7 ms earlier across the five pairs. There were 65 intervals between changed frames on 643 and five on 644. Every 644 first entry still showed the initial map followed by one detail update. The 643 renderer spent additional frames on its 220 ms path animation. The first-frame ranges overlap on both fixtures. Physical pointer latency, compositor deadlines, main-thread attribution and repeated use resource measurements require separate checks. [Raw paired observations](native-browse-refinement-644.json).

## Verification

- The focused run passed 32 XCTest and 23 Swift Testing cases. It covered the held map update, unchanged viewport, existing keyboard and pointer actions, hit testing during an intentional morph, and retirement of stale actions.
- The complete Swift run passed 1,069 XCTest and 326 Swift Testing cases, with seven opt-in XCTest skips.
- Prepared **0.8.398 /644** passed strict signature verification and the five bound-scan checks on its exact packaged helper. The 643 executable, helper and Info.plist matched their pre-build fingerprints. The desktop binary still declares macOS 12.0 as its minimum.
- Cleanup removed 1,297,362,944 allocated bytes of owned scratch after the build, XCTest, helpers and window probes exited. Both comparison packages are retained.
