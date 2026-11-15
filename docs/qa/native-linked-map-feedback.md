# Native linked map feedback

Source `b932ef2`, prepared Refined `0.8.51` /297. This checkpoint connects the native chart and Contents list, retires input behind the expanded pane, and removes the misleading Insights focus after a pointer activation of More. It preserves every feature and cleanup choice.

## UI review

| Before | After | Why |
| --- | --- | --- |
| The side list had its own SwiftUI hover state and no corresponding map feedback | Native row tracking and map input share a context-scoped visual focus | Relate a folder and its chart region without publishing page state |
| Rings rebuilt its SwiftUI center presentation on hover | Reused native text fields update the center readout | Keep repeated feedback inside the native renderer |
| A late row exit could conflict with newer chart focus | Context, source and owner leases admit updates and clear only their own focus | Keep rapid changes and replaced data coherent |
| An invisible retained map behind pane expansion could execute a captured accessibility action | The underlying workspace is disabled; native actions and hover bindings retire | Prevent an action against hidden content |
| Clicking More explicitly focused Insights while the page stayed on Storage | More changes the tool bank without selecting or focusing Insights | Selection and the visible page now agree |

The shared model is main-actor isolated and has weak receivers. It carries no file-operation or cleanup-selection authority. Exact path/node/kind identity prevents stale same-name items from being reused. Context replacement clears old registrations, and notification delivery rechecks each lease against reentrant retirement. Same-item input from the same source returns before broadcasting. A chart sector transfers ownership even if its visual index already matches a row-driven focus. A descendant sector highlights its actual folder row; summaries retain their visual-only role. A row with zero unique bytes does not highlight an unrelated sector.

The center remains click-through for parent navigation, exposes a native accessible name/value, and reuses its fields through hover changes. All three map modes retain their native geometry/layers. Reduced Motion, detachment, disabled views and stale actions retain their existing admission guards.

## Verification

The full debug native suite discovers **470 XCTest functions**: **468 pass and two optional integration gates skip**. All **232 Swift Testing functions** pass: **700 successful functions, zero failures**. The skipped gates are the real-helper observation and authored signed-architecture fixture; their earlier enabled evidence remains separate. A subsequent focused run corrects only the timing report's stationary-publication field: the original assertion already passed, but the log had evaluated it after the changing-input loop.

The expanded-pane regression initially failed two assertions against the old behavior: the retained map remained interactive and its old accessible action invoked the callback. Both pass after disabling the retained workspace. Restoring the layout admits a fresh action. Transport is restricted to the authored URL protocol in this test.

Model/native cases cover source ownership, late exits, replaced context and node identity, weak release, reentrant retirement, zero-weight rows, summaries, native center accessibility, click-through behavior, disable/re-enable and teardown. Mounted Explore hosts cover Rings/Blocks/Columns × allocated/unique × light/dark × idle/row/chart/clear: **48 captures**. Native map and row frames remain identical, existing cleanup selection is unchanged, geometry is reused, and EbbStore/ExploreState publish **zero** changes during the exercised hover sequence.

The dense direct-work case uses a 241-node authored tree, 12 rows and 240/220/68 rendered regions. Per mode it consumes 1,000 stationary inputs and 1,000 changing row transitions. Stationary publication count and geometry rebuild count are zero. Debug median synchronous changing-transition costs were approximately **470 µs /344 µs /143 µs** for Rings/Blocks/Columns. These include timer overhead, use Reduced Motion, have no changing-input warm-up and do not control host load. They are neither a before/after speedup nor live input-to-display/FPS measurements. Exact samples/checksums remain in the JSON.

## Live desktop checks

CUA became available after the preceding tooling failure. First the previous isolated `0.8.50` /296 copy was exercised; that session reproduced More's misleading Insights focus. The closed isolated copy was then updated to `0.8.51` /297 with its identity, environment, private home/port and fixture installer preserved.

In the new live 1200-point-wide window, initial Storage fits without an outer scroller. More reveals the persistent seven-tool bank without highlighting Insights; Back returns to Storage. Browse presents the native map and Contents list. Rings keyboard input updates the center to `code`, dims unrelated regions and highlights the corresponding list row; the file checkboxes remain unchecked. Blocks and Columns render, pane expansion stays inside the app, changing to Columns while expanded works, and Esc restores the regular chart/list layout. These observations are from tool screenshots/AX state, not saved component PNGs and not frame-timing proof.

**Pointer hover is still a live-QA gap.** CUA exposes no separate mouse-move/hover command. Blank row-padding clicks did not produce a visible row-to-chart hover change, even after a title-bar click made the toolbar visibly active. This does not distinguish input-delivery behavior from a tracking issue; no pointer-hover pass or defect resolution is inferred. Direct native row-entry tests pass, but physical pointer/trackpad behavior needs its own observation. The optional documented `launch_app` method was unavailable (`cua.computer.launch_app is not a function`); the exposed window Raise action and ordinary title-bar click were used. No alternate synthetic-input system was used.

Only the private QA copy was launched and quit. Its absence was observed in the running-app inventory before final closed-app verification. No scan, cleanup, app removal or host maintenance action was run during these visual checks.

## Package and scope

The prepared app and isolated QA copy pass strict deep signature checks. Exact hashes, preserved comparison/normal fingerprints, original process checks, three retained component images and owned-artifact cleanup are recorded in [the evidence](native-linked-map-feedback.json).

The normal Refined target remains `0.8.31` /277; the previous prepared `0.8.50` /296 comparison is preserved. Prepared and normal Refined share a bundle identifier. To inspect the candidate unambiguously, quit the old Refined app and open `dist/native-refined/Prepared/0.8.51-297/ebb Refined.app` explicitly. The agent did not quit or replace the normal app.

No Go/web/API behavior changed, and their broad suites and exact packaged-helper integration were not repeated. This is not a whole-app leak-free, complete security-audit, full visual-quality or complete reference-parity claim. Live pointer/motion profiling, broader branding/UX work, binary slimming with reliable recovery, updater coverage and the remaining native product scope stay open in [the coverage inventory](../NATIVE-COVERAGE.md).

After all owned compilation and testing ended, identity-checked build/render roots were removed: **1,048,813,568 allocated artifact bytes**, about **1,000 MiB**. Three inspected component images remain. Final candidate/previous/normal/QA signatures and fingerprints passed, the private QA copy was closed, fixture installer bytes matched, and original normal/Preview/installed-service process IDs remained observed unchanged. Foreign build activity and unrelated directories were preserved.
