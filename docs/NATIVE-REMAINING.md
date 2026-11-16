# Native delivery backlog

Authoritative remaining-work index, November 16, 2026. Preserve this list across sessions; update evidence and status in place. A focused fix does not complete its parent workstream. Earlier requirements remain in NATIVE-REDESIGN.md and detailed feature boundaries in NATIVE-COVERAGE.md; this index does not replace or narrow them.

Latest prepared checkpoint: **0.8.97 /343**, sources `9d86f69` and `454d5df`. [Bound native source selection](qa/native-bound-source-picker.md), [package evidence](qa/native-build-343.json). Forty focused native functions, two affected Go race functions, the packaged-helper fixture journey, release/signature checks and preservation of 69 earlier comparison bundles passed. Intermediate 342 remains available. Native capture still returns `cgWindowNotFound`, so QA remains 339; live 340 compact-review and 341–343 chooser interaction remain pending. No whole-product design/performance/security acceptance is claimed.

## 1. UI and UX — open

- [ ] Cohesive, distinctive ebb design across Storage, Browse, Cleanup, Apps, Duplicates, Settings and secondary tools. Readable native typography, consistent icons/control sizes, matched comparable containers and baselines; spacious without unused wrappers or compressed text.
- [ ] Improve Blocks/Columns colors, hierarchy, side-list/chart relationships and pointer/trackpad response; preserve Rings, pane expansion and all features.
- [x] Source `1606129`: fixed native name/location/size readout shared by all chart modes and linked contents rows; long-name bounds and unchanged chart geometry checked at two sizes and both appearances. [Evidence](qa/native-map-result-continuity.md). Broader chart design and live frame-time acceptance stay open.
- [ ] Make quick actions and Spotlight/search understandable by intent; concise contextual hints, no forced tutorial. Preserve everyday, detailed and developer workflows.
- [ ] Review Homebrew operation feedback across starting/running/stopping/success/failure and navigation. Existing implementation is not final UX acceptance.
- [ ] Complete branding and in-app/menu-bar logo validation at actual sizes. Preserve the liked original identity.

## 2. Stable layout and interaction — active

- [ ] Audit every page in first-open/loading/empty/error/result/refresh states at supported sizes and both appearances. No jump, slide, bounce, overflow or focus-ring artifacts; deliberate motion must preserve geometry.
- [x] 336 Settings: same-host saving/error/retry transitions measured and corrected; eleven related test functions passed across validation runs, live save/restoration verified. General Settings redesign remains open.
- [x] 337 source `57d15dd`: measured and corrected scan-location resizing, history refresh-label movement and empty-to-service-card insertion. Connections now has bounded two-column content; twenty focused functions passed. [Evidence](qa/native-connections-layout.md). Prepared package and live Connections, scan-path reset and history refresh verified.
- [ ] Continue the first-open/loading/empty/error matrix in remaining secondary tools. Connections now reserves a compact ignored-findings summary and uses existing status/Details/Retry space for read failures. Six focused test functions passed, including same-host summary transitions and all Settings pages at both test sizes/appearances. [Evidence and fixed overflow](qa/native-settings-findings-stability.md). An additional held-response 503 test verifies the real connection-error path without geometry change or writes; an 80-long-title review test verifies bounded scrolling through the last action in both appearances. Build 339 verifies native mouse hide/show and Escape dismissal. A follow-up Tab → Space route restored the suggestion successfully. Source-tested compact opening height remains stable after clearing the last suggestion; it is packaged in 340, with live placement still pending due to unavailable native capture.
- [ ] Resolve remaining first-frame paint concern in duplicate result presentation; settled screenshots are insufficient.
- [x] Source `1606129`: ordinary duplicate refresh preserves the native list and its scroll position instead of recreating the whole page. Broad/reference mode changes retain their separate sizing reset, and new results still clear keeper choices. [Before/after fixture evidence](qa/native-map-result-continuity.md). This does not close first-frame painting.
- [x] 335: comparison enlargement retained through refresh/navigation, status-location loading shift removed, duplicate error feedback no longer inserts a row. 21 tests and live comparison verified.
- [x] Default Storage no outer scroll at minimum supported content size; Browse pending layout checked across Rings/Blocks/Columns. Broader page matrix remains open.

## 3. Measured performance and resources — open

- [ ] Cold launch/scan, large inventories, fast page changes, chart interaction and search latency: reproducible measurements and budgets.
- [ ] Whole-app frame-time, CPU, memory and leak/lifetime inspection. Narrow component measurements do not establish global smoothness or zero leaks. 337 allocation tracing found AppIntents/LinkServices and AppKit accessibility roots, including growth from observation alone; [evidence and remaining controls](qa/native-connections-layout.md#allocation-investigation). Do not classify this as an ebb-owned defect or a clean whole-app result without isolating it further.
- [ ] Cold-load/complex-glob search, large live libraries and native scan/FFI opportunities; optimize measured bottlenecks without weakening safety.

## 4. Apps, removal and reference parity — open

- [x] Source `875a9c4`: searchable native kept-file inspector with separate relationship/reason/path, located review notes and earlier-check labelling. Native keyboard navigation, teardown and retained Files/Notes viewport verified. [Evidence](qa/native-kept-files-review.md). No new removal authority or parity claim.
- [ ] Explicit source/feature comparison against Pearcleaner and open-source Mole; CleanMyMac as UI reference. Do not claim full parity from README inventories.
- [ ] Broader app roots/vendor nesting, metadata/signature/nested-extension identities, related-file and orphan discovery. Explain association, freshness and reasons for retaining uncertain/shared/protected files.
- [x] Source `05f5605`: initial selection now excludes name-only/unrecognized relationships; saved inventory starts with the eligible bundle only and absent-app inspection starts empty. Explicit selection/shortcuts and backend revalidation remain available. Initial/live/refresh/absent/legacy/native-lifetime checks passed. [Evidence](qa/native-app-initial-selection.md). This does not establish exclusive ownership or close broader discovery coverage.
- [ ] Investigate leftover LaunchAgent/service plists with provenance. Existing Apps → Helpers journey is partial coverage, not ownership proof or removal authority.
- [ ] PKG/plugin, language pruning, safe binary slimming with exact-original recovery, Steam-related coverage and broader developer/system maintenance.
- [ ] Updater coverage beyond existing Homebrew flow, custom/dual prefixes; app-removal watch persistence, closed-app operation and notifications.
- [ ] Complete native chooser/drop/Open With, menu-bar and remaining host-level journeys. Never remove real user data for QA.

## 5. Duplicate discovery and comparison — partial

- [x] Independent selected-folder discovery, exact-content groups, reference-file search, PNG/multi-page PDF preview, chosen keepers, reviewed Trash and byte-for-byte Undo verified against the real helper and owned fixtures.
- [ ] Similar-image/content discovery and richer visual comparison; keep resemblance distinct from exact identity and never make it automatic deletion authority.
- [ ] Refine alternative result presentations, metadata comparison and large-result usability beyond existing Compare/Groups filters and targeted review.

## 6. Cloud and external storage — open

- [ ] Optional iCloud, Google Drive, Dropbox, Mega and other mounted provider/external locations.
- [x] Read-only source catalog foundation `463c6da`, now included in 341: mounted disks remain separate from bounded CloudStorage/conventional-folder candidates; native metadata, placeholder/unknown/alias states and incomplete discovery are explicit. Local-token-only API, cancellation, path limits, changed-container rejection and native owned fixtures passed focused race checks. [Implementation and evidence](qa/native-storage-catalog.md).
- [ ] Complete source-selection journey: 341 adds a fixed native location chooser, retained refresh, explicit custom folder handoff and fresh selection checks. Thirty-one focused tests pass; [evidence and limits](qa/native-storage-picker.md). Engine source `49c5b4b` / `9b2548d` now supplies descriptor/volume-bound scanning, pinned-root fallback opens, failed-publication protection and a dedicated endpoint that cannot silently downgrade on an older service. [Contract and validation](qa/native-bound-scan-root.md): full Go tests (30 packages), full affected race suites and final route checks pass. **343 wires native selection capture, rescan/custom-folder and disk-entry handoff to `/storage/scans`**, retaining the originating connection and saved root identity. Catalog folder observations must match the service’s returned object observation, so older engines cannot silently ignore the added request constraint. Forty native functions, two affected Go race functions and the packaged-helper capture/scan/rescan/replacement fixture pass; [evidence](qa/native-bound-source-picker.md). Bound rescans currently require full walks; descriptor-bound incremental performance remains open. **Next: actual provider/offline/disconnection and unsupported-filesystem UX, plus live native verification when capture is available.** Actual provider/offline/disconnection, unsupported-filesystem UX and live native input remain open; do not mark them complete from fixture checks.
- [ ] Placeholder/no-unrequested-download policy, offline access, permissions, disconnection, volume identity changes and sync-deletion semantics; explicit safe review boundaries. Source starting points: `walk/inspection_location.go` binds ancestor identity and refuses native sync-root/dataless provenance; `walk/walk.go` skips dataless directory traversal and marks selected placeholders incomplete. `clean/guard.go` also protects CloudStorage/Mobile Documents plus a finite legacy provider-name list. This is existing protection, not complete provider discovery/support: custom roots, Mega and real provider/disconnection journeys need explicit coverage without relaxing removal guards.

## 7. Distribution and final verification — open

- [ ] End-to-end functional/correctness/security/reliability audit, cancellation/race/failure recovery and user-visible truthful outcomes. Use fixtures; no blanket safety guarantee.
- [ ] Direct-distribution readiness and Mac App Store sandbox/security-scoped roots/helper/entitlements feasibility. Preserve feature roadmap when capabilities differ.
- [ ] Later phase: native-service connection for the web UI, with API compatibility and measured current-versus-native benchmarks before adoption.

## Working rules

No worktrees; use the current redesign branch. Preserve earlier checkpoints and comparison .app bundles; do not reconstruct missing old packages unnecessarily. Remove only completed owned build/QA artifacts after checking they are unused. Existing source, user files and unrelated tools remain intact. Keep evidence linked per change; mark only verified scope complete. Disk/application/system maintenance is the reference scope; paid Mole fan/camera/microphone tools are excluded by the user's choice.
