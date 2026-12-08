# Native desktop craft and performance plan

Owner request: a readable, spacious, coherent native desktop tool with useful charts and complete application removal. The custom navigation direction remains. Web layout parity is not a constraint. Native behavior, reliable data and measurable performance take priority over decorative motion.

## Execution order

1. Record reference behavior and reproduce defects; retain realistic sparse, long-name, large-number and large-list fixtures.
2. Readability and structure: 14–15 pt body, 12–13 pt metadata, generous row heights, a usable initial window, properly sized branding, separated scroll chrome, and explicit scan controls.
3. Continuous map navigation: keep the rendered folder until the next response is ready, reject late responses, retain native layers, use correct hit geometry during transitions, and verify all size/age modes with conservation checks.
4. Application management: a selectable inventory and a clear application detail/review surface, individually reviewable related files, precise identity matching, running-app handling, and a real removal/restore lifecycle. Exercise it only on generated disposable app bundles.
5. Benchmark current API/Go engine against native in-process/FFI candidates using the same fixtures, metrics and correctness contract. Move measured bottlenecks, not operations chosen solely because their implementation language sounds faster.
6. Validate every screen in the native app at supported sizes and in both themes. Re-check scrolling, keyboard/pointer navigation, folder transitions, chart expansion, scan start/stop, app review/removal/restore and error/empty states. Package and record remaining release limits.
7. Final architecture proposal: preserve the existing web API contract while allowing the desktop and web service to share a measured native engine boundary. A full service replacement follows contract and benchmark parity, not this UI refactor by assumption.

## Confirmed baseline review

| Before | After / acceptance criterion | Why |
| --- | --- | --- |
| Uncached folder navigation clears `slice` and `children` before the response | Existing map stays mounted; the new path and tree are applied together | The current implementation creates a visible loading gap and discards native render state |
| 9–12 pt navigation, table metadata and age labels | Readable body/metadata sizes at the normal desktop window size | Content should not require zoom or unusually good eyesight |
| Age labels/values have narrow fixed columns with wrapping allowed | Labels and numeric values stay on one line, with enough width and a stable row height | Wrapping changes chart alignment and makes comparisons unreliable |
| Small detailed app icon, 9 pt rail labels | Larger high-resolution brand and readable navigation labels | Brand and navigation need a clear, stable presence |
| Passive disk label presented as compact native toolbar glass | Plain workspace context with meaningful controls and an explicit primary Scan action | A static label should not look like an unexplained button |
| Scan actions hidden behind an icon/menu; progress is tiny toolbar text | Visible scan/choose-folder actions and a dedicated live progress surface | Location, progress, cancellation and completion should be understandable |
| Overlay scrollers can cover trailing content | Native scroll containers reserve a scroller gutter or provide safe trailing content space | Actions and values must remain readable while scrolling |
| Disk label text uses a rough brightness threshold | Contrast selected from relative luminance; labels drawn only when they fit | Readability matters more than putting text in every region |
| History joins snapshots of different roots into one trend | Choose one scanned root; timeline and comparisons use only its snapshots | Different folders are not a meaningful single growth series |
| Apps expands dense rows and always plans the full bundle ID | Native inventory/detail split and exact application/related-file selection | Duplicate installs and personal Library data need deliberate selection |
| Shared name/group-container matches treated as exclusive app data | Shared targets stay and explain why | Matching a name does not prove exclusive ownership |
| Undo restores files but leaves them absent from the working scan | Refresh the containing directory and recompute findings, then persist | Apps and charts should reflect a completed restore |

## Reference provenance

- Pearcleaner: https://github.com/alienator88/pearcleaner, inspected at `7724df7111bff82ae243301cf701992ef05ecf19`. Source declares Apache 2.0 with Commons Clause. Use workflow and UX observations as reference; do not incorporate restricted source into this MIT codebase.
- Mole: https://github.com/tw93/mole, inspected at `e10c51a743d0aeb2e118b580decf96a89b8d2374`. Public repository is GPL-3.0 CLI source; its README identifies the native Mac app as a separate download. Use precise review and removal behavior as reference, without copying its implementation.
- https://github.com/kevinSuttle/puppet-appcleaner is an AppCleaner installation module, rather than the application's implementation.
- https://github.com/Appcleaner-App describes a utility/resource hub. Do not assume it is the original AppCleaner implementation.

## Evidence to retain

Separate correctness, UI presentation and performance evidence. A passing data test is not evidence of readable text or fluid frames. Record benchmark hardware, build configuration, fixture size, allocated/logical byte definitions, repetitions, median/p95, CPU/RSS where available, and exclusions. Record API compatibility separately from scan throughput.

## Progress

- Baseline sources and reference licenses inspected.
- Readable window, navigation, scan controls and separated scroll gutters implemented and inspected in both themes.
- Folder rendering retained during delayed responses; same-path native layers interpolate instead of replacing the map. Allocated/unique slices, synthetic remainder nodes and root-specific history covered by regression tests.
- Apps now uses a native selection list and a separate grouped file review. Exact app paths and individual related paths survive API encoding. Duplicate installations and shared/group data are kept conservative.
- Disposable Aurora Studio bundle + support + preferences moved to Trash and restored through native UI. Deselected cache and shared container remained present. No real apps were removed.
- Live restore verification exposed a missing tree refresh; targeted native re-enumeration and finding refresh added after Undo, serialized against scans/cleanup.
- 175,000-file and separate one-million-file disposable fixtures exercised. The latter exposed a journal-recovery wait of up to one minute before file enumeration. Interactive replay now waits at most one second, then falls back to a full scan; an unacknowledged flush cannot be trusted. Background/gentle scans retain the longer recovery window.
- Native bulk reads check cancellation between batches. Live QA displayed 175,074 examined files during the million-file scan and returned to the retained snapshot after Stop, within the next 0.65-second tool observation. This is observed interaction evidence, not a formal latency percentile.
- Updated Undo re-tested through the UI: Lumen moved to Trash and returned to the inventory without a full scan. Long app names, shared-data locks, both themes and in-pane chart expansion inspected.
- Older shared engines are capability-checked before selective removal is submitted; they cannot silently ignore the selected-item contract.
- Native/service benchmarks recorded in `docs/NATIVE-ENGINE-DECISION.md`; measured Foundation plist improvement implemented. Final packaged checks completed; `ebb Preview.app` 0.3.0 (194) is separate from preserved `ebb Studio.app` 0.2.0 (193).

## Final verification

- Go: 370 tests across 33 packages; `go vet ./...` passed.
- Go race checks: 178 tests across app/apps/plist/clean/walk/server passed.
- Swift release: 47 tests passed.
- Web: TypeScript check and 70 tests passed; generated API types current. Web layouts unchanged.
- Native integration smoke: authentication/discovery, scan, findings/volume/apps/history, charts/sources/packages/search/details/notes, cleanup approval/Trash/undo, duplicates, settings and SSE passed in a fresh disposable home.
- Live native QA: light/dark, 1380-wide and minimum 1200-wide windows; custom navigation, table rows, scroll gutters, age labels, sunburst/treemap/icicle, in-pane expansion and Escape, grouped app selection, removal and restore, large scan progress/cancellation, duplicate search and keeper selection.
- Strict deep package signature verified. CLI helper reports 0.3.0.
- Comparison branch: `feat/native-polish`; baseline: `compare/native-studio-193`.

## Compatibility and remaining release limits

The live shared engine on this machine was observed at 0.1.6. It was left running for the existing apps. Restart those older ebb windows/background service before opening Preview to use the bundled 0.3.0 engine. The native removal screen explicitly detects an older engine and disables selective removal until it supports the contract.

Privileged bundles that macOS does not permit this user to delete remain a Finder action. No privileged helper, entitlement grant, actual root-owned app removal, notarized distribution or universal whole-disk/frame-rate guarantee is claimed. Removal testing touched only generated apps and files. Native keyboard focus feedback remains available for accessibility.
