# App detail actions and native outline — 0.8.15 /261

Date: 2026-11-14. Same `feat/native-workspace` checkout, no worktrees. This wave refines app-detail presentation and the native related-file list. Application removal, data-only reset, cache selection, deselection, Finder, quit, reconnect and every related path remain available. Go/web source and engine approval policy are unchanged.

| Before | After | Why |
| --- | --- | --- |
| Reloading the native outline discarded its highlighted file. | Restore the highlight by file key after rebuilding groups; clear it if that file disappeared. | Keyboard selection should still refer to the file the user highlighted. |
| The outline used the default representable teardown and retained selection/reveal closures while its coordinator lived. | Disconnect native callbacks, data source, delegate, control targets and bindings; discard the document and stored nodes. | A retained removed view/coordinator must stop acting and release its model owners. |
| An old-engine paragraph occupied header space above the file list. | A short connection message and Reconnect sit beside the disabled review action; its info popover keeps the version and full instructions. | Explain the unavailable next action at that action without displacing the file list. |
| Quit and the running-app warning lived in the header while the disabled review action sat at the bottom. | Put Quit and its explanation in the fixed action footer. | Keep the required next step close to the blocked action and retain steady list bounds. |
| Every protected category expanded initially. | Fully protected categories start closed, show a lock/kept label and retain their complete children. Manual expansion/collapse survives refresh. | Give selectable files priority while keeping protected details discoverable. |
| Data-only choices still said Review removal. | Say Review app data and prepare a data-reset review; build the selected-path request before starting its task. | Make keeping the app explicit and preserve the selection from the clicked action. |
| The header reserved 80 points for a 23-point app name; footer guidance used 12 points. | A 20-point two-line name fits a 70-point title region; 13-point guidance lives in an 88-point action footer. | Keep a clear hierarchy and readable guidance without compressing the 58-point native file rows. |

## Evidence and geometry

Three controlled native-outline regressions failed before the fix, with **ten assertion failures**: highlight continuity and Space after refresh; actions still connected after dismantling; retained selection/store owners. The teardown test uses an explicit autorelease pool and retains both coordinator and scroll view. This establishes this component's release behavior, not an application-wide zero-leak guarantee.

Additional checks cover removal of the highlighted file, unchanged scroll origin with an offscreen highlight during metadata refresh, manual group expansion/collapse surviving new node objects, protected paths remaining present, and the existing 2,000-location inventory/outline cases. No file list is truncated to achieve the new presentation.

The minimum content profile is derived from the declared 1200 × 740 workspace, 88-point navigation rail and 36-point status area. Hosting the Apps page at 1112 × 704 yields an actual **781-point** detail area. Its file viewport is approximately **299 points** after the change. A separate 610-point component stress size is below the current workspace minimum and is not evidence that the shipping window can shrink that far.

At a controlled 781 × 600 detail canvas, the normal file viewport changed from approximately 289 to 290 points; the old-engine case changed from **217 to 290**. Ready, running, old-engine, protected and long-name states now retain the same measured list height in this fixture. These are rounded component measurements, not live-window timing or frame-rate results.

The final release native suite passed **208 XCTest cases + 12 Swift Testing functions**. The nine new cases comprise six outline lifecycle/interaction checks and three layout checks. The exact packaged 0.8.15 /261 helper passed native integration and engine handoff smoke flows, including app-data-only Trash/undo and existing approval/partial-receipt boundaries. Strict candidate and closed private QA-copy signatures passed. Helper SHA-256: `d4de7420a8f0ae00316c46d179665b92cfd816c5d47c2f44134ba05c3c0032b6`.

Render tests cover fourteen detail states across light/dark appearances, four data-only/empty footers, two connection-help views and the minimum Apps content profile: **21 component renders**. Representative artifacts: [old connection layout](native-app-detail-before-legacy.png), [new connection layout](native-app-detail-after-legacy.png), [running app](native-app-detail-running-dark.png), [long name](native-app-detail-long-name.png), [connection help](native-app-detail-connection-help.png), [minimum Apps content](native-app-detail-minimum-workspace.png), [data-only footer](native-app-detail-data-only-footer.png). The fixture app icon is a fallback because its synthetic bundle is not installed.

The original QA installer was hash-verified unchanged. [Machine-readable evidence](native-app-detail-refinement.json) records counts, geometry, binary hashes, logs and cleanup allocation. Owned Swift build intermediates were removed after all jobs ended. Comparison packages and user directories were preserved. The unchanged broad Go/web suites were not repeated. The existing NativeTableInteractionTests weak-variable warning is unrelated to this wave.

## Design and remaining checks

Applied principles from `ui-ux-pro-max`: clear action hierarchy, readable supporting text, stable asynchronous regions, details on demand, and efficient list presentation. Its generic design-system search suggested landing-page/chat styling and web fonts, which do not fit this native utility. The existing ebb palette and native system typography were retained. Maintenance was inspected at source; its already concise flat layout was kept. Native Spotlight/DNS administration, wider reference parity and real host-maintenance validation remain open.

Live QA did not run: `cua.getApp` failed with `Sky Computer Use native pipe startup failed`. AppKit-hosted nonvisible renders do not establish real focus behavior, active-button tint, menu operation, popover presentation or scrolling feel. When the host returns, test Finder, all selection presets, data-only review, Reset app, Quit with an app that has unsaved changes, connection help/reconnect, group expansion and Space through scan refresh. Then verify actual fixture Trash/undo through the revised controls. Earlier scan/detail/popover GUI gates remain pending.
