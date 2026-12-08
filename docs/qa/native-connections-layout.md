# Connections layout and secondary state geometry

November 16, 2026. Source `57d15dd`. This is a bounded delivery within [the remaining-work index](../NATIVE-REMAINING.md).

## Verified problems and changes

- The scan-location text field shrank 90.5 points when the first character introduced the Use this Mac button. Its action now keeps its place and is disabled for the already-default root. Same-field tests cover empty, first character, long Unicode path and clearing at 720/1112-point content widths.
- Removed-files history moved its footer label 23 points when Refreshing history added a spinner. A fixed progress slot now preserves both the label and the existing native table during a held refresh.
- The service pane initially occupied zero height, then inserted its whole card after its first status response. Its card, status, progress and action regions now exist from the first read, including failed and unsupported responses. No service-changing action becomes available before status is known.
- Connections previously used a full-width service card followed by web access and disks; disks fell below the first viewport in live QA. It now uses two columns: service/recovery on the left, web access and disks on the right. Both right-hand cards reserve their viewports while loading. Long inventories scroll within their cards; no rows are discarded. A changed connection clears the previous connection’s lists before reading the new endpoint.
- Narrow rendering exposed truncation of the service review button. Main service actions and diagnostic/recovery actions now occupy separate rows. The update/restart operation still opens the existing review and preserves all confirmation and sample-workspace guards.

## Verification

Final focused run: 20 functions passed (10 XCTest plus 10 Swift Testing), zero failures. It includes all Settings categories at 720/1112 points in light/dark, same-host save/error/retry regressions, scan-path geometry, held history refresh, history state/layout, service review/recovery and three initial-service outcomes. The Settings Connections document is 460 points inside 496/532-point viewports, with no outer scrollbar in these default states.

A dedicated populated-card test uses twelve long web origins and twelve disks including Unicode names and read-only metadata. At 326/522-point card widths in both appearances, the first-data update keeps the two scroll viewports unchanged; content remains vertically scrollable and does not grow horizontally. Rendered labels and actions remain visible. Narrow populated cards and narrow full Connections renders were inspected.

Initial failures were recorded rather than hidden: measured pre-fix geometry failures established the bugs; a missing render-output directory caused the first render-enabled run to fail; the new test initially needed an AnyView wrapper matching its mount helper. These test setup errors were corrected before the final passing run.

This does not certify whole-app frame pacing, leaks, accessibility, design completeness or real-host service mutation. The duplicate first-frame paint concern and broader workstreams remain open.

## Delivery

Prepared **0.8.91 /337** and the isolated QA copy passed strict deep signature verification. All 63 earlier comparison bundles were unchanged. Live Settings reported Engine 0.8.91 and showed the service, allowed origin and both connected disks in the first viewport without an outer scrollbar. Editing the default scan location to `/` and using Use this Mac restored the unchanged saved draft without a save or scan. Removed-files refresh retained the selected restored PDF and 26-row receipt list. The refresh completed before the settled live observation; its held intermediate phase is covered by the mounted regression.

No real service change, access revocation, removal or scan was performed. The normal installed app and Preview process remained untouched.

## Allocation investigation

An ordinary QA session produced a nonzero `leaks` report (738 reported allocations / 36,000 bytes). It was not treated as proof of an ebb-owned leak. The isolated QA was restarted with `MallocStackLogging=lite`, and allocation contents were excluded from reports. [Structured evidence](native-connections-allocation-trace.json) records the traced baseline, post-navigation and observation-only samples.

All reported root allocation stacks were in framework paths: three XPC cycles originated in AppIntents/LinkServices; custom actions originated in `NSToolbarItemViewerAccessibility.accessibilityCustomActions`; arrays originated in AppKit accessibility observer teardown/notification copying. There were no non-entry-point ebb frames in those root allocation stacks. Three accessibility reads with no navigation or input still added 63 reported allocations / 4,032 bytes, so automated inspection itself affects this measurement. This is evidence of framework/observation involvement, not a blanket leak exemption or an excuse to disable accessibility.

The combined navigation script timed out, so no exact repeated-cycle count or per-navigation slope is claimed. Remaining work: minimal native toolbar comparison, navigation without an accessibility observer, other supported macOS versions, retained-object lifetimes and broader long-session profiling. The tracing environment key was removed afterwards; the exact pre-tracing environment hash and strict signature were verified. Instrumented memory footprints are not used as normal release memory budgets.

Completed-build cleanup removed **895,954,944 allocated bytes** after confirming the scratch directory had no open files. All 64 retained comparison bundles and 2,300 source/evidence files were unchanged by cleanup. Small logs/renders remain for diagnosis.
