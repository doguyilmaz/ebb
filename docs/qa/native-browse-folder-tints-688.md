# Make nested folders legible in Blocks and Columns

| Build 687 | Build 688 | Effect |
| --- | --- | --- |
| Delivery, Editorial and Visuals shared the Projects header tint. Each folder repeated the same first, second and third file colors. | Each nested folder uses a distinct tint derived from its outer branch. Its files use shades of that tint. | The folder heading and the files belonging to it read as a group. |
| The top-level Contents row identified the full branch. | The outer branch keeps that matching swatch. Nested tones are derived from the original sibling slots. | The outer relationship remains available when switching map layouts or returning to a parent. |

## Signed desktop verification

Builds 687 and 688 used independent homes with the same generated directory hierarchy and payload sizes. Light foreground inspection reproduced the repeating fills in both 687 views. The 688 light render showed three different groups with distinct headers and matching file fills. The dark Columns window showed the same groups with contrasting label ink.

In Blocks, the replay checked `Projects/Editorial/Frame-01.mov`. Two parent actions restored Editorial and then Projects in the native readout. Switching to Columns kept the draft and the Projects highlight in the map and Contents. A second drill-down opened Delivery, where its own `Frame-01.mov` checkbox remained clear. Review from Delivery contained one unapproved action for the exact Editorial path. Discard and two parent actions returned to the root with the draft still selected.

The helper reported no pending reviews or operations at teardown. All 11 generated payloads and both recorded scan files kept their hashes in the replay. The prior app executable, helper and metadata kept their fingerprints. The candidate passed strict signature verification and five packaged bound-source checks.

## Layout and response checks

The 25 focused XCTest and 26 Swift Testing cases passed. The new regression verifies two sizes in light and dark, three sibling folder fills, distinct fills for corresponding same-named files, and separate shades within one folder. Switching to age coloring gives equal dates equal fills. Switching back restores the folder colors without rebuilding geometry.

A separate synchronous AppKit check exercised 600 highlight updates and 30 folder round trips per mode in Debug. The Blocks and Columns highlight p95s were 9.38 µs and 9.04 µs. The folder round-trip p95s were 11.57 ms and 9.43 ms. Highlight work made zero geometry rebuilds in all three modes. These are component observations from one run. Physical trackpad frame pacing and spoken VoiceOver remain open.
