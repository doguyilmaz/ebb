# Native disk map refinement — 0.8.18 / 264

Implemented in the existing `feat/native-workspace` checkout on 2026-11-14. This is a focused chart correctness, interaction and ownership pass in the ongoing native product review.

## Behavior

Rings, Blocks and Columns retain the same sibling palette slots as the Contents list. A zero-byte or fully shared sibling no longer shifts the colors of later folders when Unique data is selected. Age, appearance, display scale and Reduce Motion updates refresh the existing layers without rebuilding geometry or clearing a valid hover readout. Actual data, space-weight and size changes still rebuild their geometry.

“Other items” and “N small files” are chart summaries. Activating them opens the containing folder in the native List view, clears an old text filter and restores an expanded chart to the workspace. The handoff preserves cleanup selections. Summary rows also appear in Contents, with a concise Browse folder contents action and no cleanup checkbox. The map, context menu and accessibility actions use the real containing folder, including nested summaries; a virtual summary name is never used as a filesystem cleanup target. Kind 3 may summarize folders as well as files, so it is described as items.

The summary fills are opaque, appearance-aware neutral colors. The previous use of a translucent label color as a fill made the contrast calculation choose the wrong text color. Normal chart palettes and age colors remain available. Long labels truncate inside their chart/list space; full labels remain in accessibility/help.

Pointer folder navigation retains the existing native layer reuse and 220 ms path morph, and now retargets a reused layer’s fill over the same interval. Keyboard/AX folder activation and Command-Up navigation update without a morph. Arrow-key highlighting is immediate. Reduce Motion cancels existing shape, opacity and text animations and suppresses new ones. The Sunburst center has a Parent folder accessibility action. These are component/source invariants, not live animation or FPS measurements.

Native actions carry a data-generation identity and resolve against the currently rendered map. An accessibility press already queued before navigation, a retained context-menu command, disabled/re-enabled views and detached views cannot act on a retired dataset. Actions are also refused while new configuration has not yet been laid out. Disabling clears the hover tooltip and dimming. Dismantling removes tracking, accessibility children, animations, layers, stored data and callbacks, including callbacks that would otherwise retain the store while the native view remains retained.

## Evidence

[Machine-readable results](native-map-refinement.json) contain final checks, package hashes and cleanup measurements.

The first five tests failed with **13 assertions** against the committed baseline: six palette-slot checks across three modes/two weight choices, three appearance-only geometry/hover checks, one stale accessibility action, two missing summary labels and one retained callback owner. Those tests passed after the changes. A separate contrast test, added after inspecting component renders while the original summary-fill implementation was still present, failed with four assertions. The original composited label contrast was approximately **2.03:1 in light** and **2.66:1 in dark**, below the selected 4.5:1 text threshold. The final opaque summary fills measure **16.23:1 in light** and **7.77:1 in dark** in the same fixture. This is label contrast, not an all-product accessibility certification.

All **208 XCTest + 62 Swift Testing functions** pass, including 16 new functions for this map pass. The additional interaction fixtures exercise pointer-equivalent summary dispatch, AX summary activation, nested summary ownership, queued AX retirement, all three retained menu commands across navigation/disable/detach, re-enabled accessibility, keyboard/pointer animation policy, cancelling in-flight animations and parent navigation. An isolated UserDefaults suite verifies the List handoff without changing real app preferences or cleanup selection.

Thirty nonvisible native component renders cover all three chart modes in light/dark at the declared 1112×704 workspace minimum: allocated size, unique size, age color, a long mixed-script name and expanded in-pane charts. Geometry assertions retain a 708×510 map in the ordinary workspace and a 1032×546 map in the expanded component. Every summary remains in the native accessibility tree. These renders and local AppKit event fixtures do not drive a running app. Retained examples: [Rings](native-map-sunburst-allocated-light.png), [long name](native-map-sunburst-long-dark.png), [expanded map](native-map-sunburst-expanded-dark.png), [Unique Blocks](native-map-treemap-unique-dark.png) and [age Columns](native-map-icicle-age-light.png). The pre-contrast-fix [dark](native-map-contrast-before-treemap-unique-dark.png) and [light](native-map-contrast-before-icicle-age-light.png) renders retain the same other map changes; they isolate the old summary fill rather than representing the entire committed baseline.

The existing held-response test still verifies that uncached folder loading retains the displayed path, slice and child list until the response is ready. That behavior already existed; this pass does not claim to have reproduced or fully fixed the user’s reported live Sunburst refresh/flicker. It removes confirmed unnecessary geometry rebuilds and stale interaction paths and preserves the prior loader/layer reuse behavior.

| Before | After | Why |
| --- | --- | --- |
| Zero-weight siblings are removed before palette indexing | Original sibling positions choose colors in every map | Keep folder identity aligned with Contents and stable across weight choices |
| Age/appearance-only changes rebuild paths and clear hover | Style refresh keeps path/layer identity and valid hover | Avoid unnecessary reconstruction and readout resets |
| Large summary sectors ignore activation and are absent from accessibility | Browse the real containing folder through List, Contents, menu and AX | Make summarized data discoverable without inventing removable paths |
| Translucent gray fill is evaluated as an opaque black/white color | Opaque neutral fill and contrasting labels | Restore readable summary names and sizes in both appearances |
| A queued old AX action or retained menu can act after navigation | Generation and rendered-data validation | Keep the command tied to the map the user chose |
| Keyboard uses the same motion as pointer navigation | Immediate keyboard navigation/highlighting; short native pointer morph | Support repeated keyboard use and Reduce Motion |
| The retained native view keeps callback owners after dismantle | Explicit tracking/layer/data/callback teardown | Give the represented view a defined end of ownership |

## Validation limits

Computer use returned **“Sky Computer Use native pipe startup failed”** and **“The browser access host is unavailable”**. No shell events or AppleScript were substituted. Live pointer hit-testing while the presentation layer moves, real context menus, focus behavior, trackpad input, perceived motion and frame rate remain pending. Static/component evidence does not prove the larger app is leak-free, visually finished, reference-complete or App Store ready.

This pass changes native desktop code only. It introduces no backend endpoint, filesystem deletion, shell execution, privilege request or imported third-party source/assets. The exact packaged helper passed native integration and engine handoff checks in disposable fixtures. Both the candidate and closed private QA copy pass strict signature verification; the QA copy is 0.8.18 / 264, and its preserved installer hash is unchanged. The QA app was not launched. The installed daemon, comparison apps and preserved fixture data are kept.

All owned build/test/package/smoke jobs were terminal before cleanup. The `macos/.build` tree (**467.4 MiB allocated**) and both completed render directories were removed after retaining seven review images. Small text logs remain for the recorded evidence. Comparison apps, the installed daemon and preserved QA fixture remain in place.
