# Native product coverage and remaining work

Working branch: `feat/native-workspace`. Work stays in this checkout; no worktrees. Primary app icon and existing comparison packages are preserved. Build intermediates and completed, owned QA artifacts are removed when no longer needed.

## Current checkpoint

Refined `0.8.20` / `266` is the current local candidate. Builds 248–261 refined scan freshness, small-file browsing, scroll restoration, partial cleanup receipts, path details, review popover ownership and app detail actions; their focused QA records remain under `docs/qa`. Build 262 adds read-only native System activity, including CPU, memory, storage/network rates and ranked processes. [Activity evidence and limits](qa/native-system-activity.md). Build 263 replaces expanding cleanup cards with a native category/item outline and a separate inspector, retains every recorded target location and fixes stale-connection ignore updates; [cleanup evidence](qa/native-cleanup-workspace.md). Build 264 stabilizes map colors across weight choices, preserves geometry on style changes, makes chart summaries browseable, fixes summary-label contrast and guards retired native actions; [map evidence and live-QA limits](qa/native-map-refinement.md). Build 265 uses native app-list/icon cells, preserves app choice through search and edited removal choices through browsing, and fixes running-status scroll jumps and list teardown; [library evidence](qa/native-app-library.md). Build 266 gives History a native searchable comparison table with every returned change, stable loading/error geometry, reconnect-safe comparison/restore completion and single-scan date/expansion fixes; [history evidence](qa/native-history-workspace.md).

The packaged helper is checked with isolated fixture integration and handoff tests. The ordinary candidate can still attach to the installed `0.1.6` daemon; that daemon and the running Preview are preserved. Selective app removal and verified duplicate removal stay disabled when capabilities are missing. Native reconnect clears cached capabilities even for an unchanged scan and preserves compatible selections; [identity/reconnect record](qa/native-engine-identity-and-reconnect.md). The later handoff protocol and tests provide groundwork, but a reviewed atomic upgrade/rollback **product flow for the real installed service remains open**. A local handoff smoke is not that rollout.

## Agreed product scope

Native macOS disk, app and system maintenance. Features and detailed screens stay available; ordinary tasks get clearer entry points and progressive disclosure. No WebView. No paid Mole for Mac fan, camera/microphone or general control-center expansion. Mac App Store is a later distribution option, not a claim of current submission readiness.

## Reference inventory

Read-only reference review, pinned on 2026-11-14:

- [Pearcleaner source](https://github.com/alienator88/Pearcleaner/tree/7724df7111bff82ae243301cf701992ef05ecf19), release 5.4.3. Source paths inspected include app/file commands, Library locations, file selection/removal UI, app updater orchestration and Sentinel. Its fair-code/source-available terms are recorded; no source or assets are imported.
- [Mole CLI source](https://github.com/tw93/Mole/tree/4abf1058879572bb4c073685efc3572b552bf248), release V1.71.0. README, command inventory, optimize catalog/maintenance/tasks, project purge, binary slimming and security design inspected. GPL code is not imported or executed.
- [CleanMyMac](https://macpaw.com/cleanmymac): task/result presentation and progressive disclosure reference, not a requirement to copy branding or every unrelated module.

This is a capability inventory and focused source review. It does not claim exhaustive review of every reference file or behavioral parity with those products.

| Capability | ebb status | Remaining work |
| --- | --- | --- |
| Disk map, drill-down, multiple chart forms, in-pane expansion | Implemented; stable palette slots, summary-to-List handoff and contrast fixes in build 264 | Component geometry, keyboard/Reduce Motion policy, retired action checks and ownership are verified in [map QA](qa/native-map-refinement.md). Live presentation-path hit-testing, menus and perceived motion remain pending |
| Engine ownership and shutdown | Shared connection/reconnect and cooperative operation drain | Held cleanup/callback and late-registration races verified in 0.8.3. Installed legacy daemon preserved. Forced restart paths, cross-process lease, definition swap/rollback and native update UI remain open |
| Full scan vs explicit change check, cancellation, saved results | Implemented and fixture-verified | Native engine comparison remains a separate measured decision |
| Large/old files and duplicate review | Implemented | Native virtual outline, direct Keep controls, pane-scroll retention and a 2,000-copy group exercised in 0.7.7; [scale evidence](qa/native-duplicate-scale.md). 0.7.8 adds stable-read proof, engine-derived extra copies, changed target/keeper refusal, regular-file review checks and a GUI-verified Keep refresh fix; [verification and concurrent-writer limits](qa/native-verified-duplicate-removal.md) |
| Recorded-file search | Correct global largest matches, bounded ranking and cancellation | A failing-after-100,000-match case is fixed. Million-entry warm substring/glob measurements, Unicode/metadata checks and native query/detail handoff passed in 0.8.2. Real-disk cold loads and complex-glob latency remain profiling work |
| Cache/log/installer/developer artifact cleanup | Typed findings/presets with native virtual categories, independent checkboxes and a separate inspector | All recorded locations are searchable instead of stopping at 50. Direct and category review retain app-owned UI source semantics; ignored/manual items stay excluded. Conditional states and stale-client annotation checks are recorded in [cleanup QA](qa/native-cleanup-workspace.md). Compare individual rule coverage with references; avoid blanket cache deletion |
| Installed apps with exact related-file selection | Implemented, with scan-bounded related files | Standard app roots, Desktop, Downloads and the chosen scan folder support one vendor-folder level; individual bundle scans work. Chrome stable nested defaults and VS Code stable data defaults now have an explicit scan-bounded catalog; shared editor data stays kept. Wider nesting/vendor naming coverage remains. Build 265 preserves edited per-app choices in memory, keeps search intent/scroll position and adds native list/icon lifecycle checks; [library QA](qa/native-app-library.md) |
| App reset keeping the bundle; cache-only selection | New native flow | Active light/dark UI and packaged-engine data-only Trash/undo fixture passed; cookies/web data excluded from cache-only shortcut |
| Shared app data and protected/authorization-requiring bundles | Kept or manual in UI/planner | Continue execution-time revalidation review |
| Orphaned app data | Implemented detector/review | Broader matching coverage, app discovery completeness and external roots remain audit items |
| Trash and operation history/restore | Implemented and fixture-verified; restore UI ownership guarded in build 266 | App-data-only Trash/undo retained the bundle and restored exact file bytes. Old restore completions cannot affect a replacement connection. Removed-files receipt presentation, pagination beyond the latest 500 operations, and outcome validation/handling when a restore succeeds before receipt append or scan refresh fails remain work |
| Saved scan comparison | Native trend, in-pane expansion and searchable complete-response table | No full-page 40-row cutoff; loading/error/filter geometry, client/task ownership and 10,000-row virtualization are verified in [history QA](qa/native-history-workspace.md). Engine explanatory/10 MB threshold and current-scan navigation remain; live chart/focus/trackpad checks are pending |
| Quick task entry points and menu bar | Native quick actions and task/file search | Task aliases, grouped results, native keyboard input and virtual table, deferred sheet handoff and stale-response rejection verified. Light/dark row drawing fixed and checked in build 245; [search evidence](qa/native-task-search.md). Backend ranking now covers every match with bounded retained IDs and cooperative cancellation; [million-entry warm measurements](qa/native-file-search-performance.md) passed. Cold-load and complex-glob end-to-end profiling remain. Active window, Launch Services reopen and preferences checked; direct status-menu traversal remains a tooling gap |
| App drag/drop and Finder handoff | Native chooser, single-app URL drop and Open With handler implemented | Chooser GUI and file-provider bridge verified; direct Finder dragging and Launch Services file-event delivery remain manual QA gaps. Intake selects only known scanned apps |
| App/file inventory export | Visible app list exports to user-chosen JSON/CSV | GUI save panels and parsed output verified. JSON includes related-file locations; other inventories remain separate work |
| Homebrew-aware package/app lifecycle | Partial package attribution | Package inventory is not a package updater/uninstaller; dedicated reviewed actions needed |
| App updates (Sparkle/Homebrew/App Store) | Missing | Public API/distribution feasibility; do not import private App Store updater APIs |
| Universal binary slimming | Missing | Signature/resource integrity and recoverability need a dedicated design |
| Live system activity | Native CPU, active/wired/compressed memory, disk and primary-network rates, top CPU/memory processes | Read-only macOS API sampling on an actor; visible-page lifecycle, bounded in-memory chart history and in-pane expansion. Release reader timing/resource evidence and component renders are recorded in [activity QA](qa/native-system-activity.md). Live GUI interaction remains pending; memory pressure, historical logging and complete Mole status parity are not claimed |
| System maintenance (DNS/QuickLook/Spotlight/diagnostics) | Native Finder-preview refresh and Spotlight guidance added | Swift-owned fixed tool sequence, review, inline result, timeout/cancel, shutdown and Demo refusal verified with owned process fixtures; light/dark UI checked. Actual host Quick Look reset/recovery, DNS, native Spotlight administration, wider diagnostics and persistent history remain work. [Evidence and limits](qa/native-maintenance.md) |
| Startup/background helper review | New native LaunchAgents/LaunchDaemons inventory | Virtual table, provenance, target availability, search and review filter. Configuration presence is not running status; public Login Items settings handoff, not private BTM database access. Unregister/removal controls and broader login-item inventory remain work |
| Automatic watch for removed apps | Missing | Optional local event monitoring with explicit lifecycle and privacy behavior |
| Onboarding/contextual help | First-scan welcome and inline hints | More concise first-use hints where they resolve an actual decision, no forced tour |

## Presentation follow-up

| Before | After | Why |
| --- | --- | --- |
| Hundreds of nested related-file cards with repeated controls | Native virtual outline, category selection and exact locations | All files remain accessible while visible cells are reused |
| Long app names change the file list's vertical position | Reserved two-line app heading | Selection does not shift the file list |
| Generic cleanup label for app-data reset | App-reset context and explicit Trash action | The review explains the task and its consequence |
| Same long app name repeated on every review row | File name leads, full location stays selectable | Differences between files are visible |
| Primary tasks buried behind technical pages | Quick actions in toolbar, search and menu bar | Users can start with what they want to do |
| Search relies on exact screen titles and loses text during selection | Task aliases, grouped native results, retained row drawing and keyboard navigation | Users can start with the operation they recognize; exact locations remain available |
| Full app icon becomes tiny and muddy in the menu bar | Original central crescent/wave as a native template image | Readable at 18 points, follows menu bar appearance |

## Distribution boundary

[Apple's Mac App Store requirements](https://developer.apple.com/app-store/review/guidelines/#hardware-compatibility) require appropriate sandboxing and prohibit root escalation and separate app update mechanisms. The trailing slash is Apple's redirected canonical URL. [App Sandbox](https://developer.apple.com/documentation/security/app-sandbox) makes file access a deliberate boundary. The current unrestricted direct-distribution helper is not represented as App Store ready. A later store build needs user-selected security-scoped roots, compatible helper packaging/entitlements and capability-based maintenance actions. The direct build's features must not silently disappear from the product roadmap.

## Verification boundary

Unit/transport checks establish specific invariants, not visual quality, zero leaks or total security. UI is exercised in an isolated app/home/port. No real cleanup is used for design QA. Reference code is never run. Record measured memory/CPU and exact operation outcomes separately; do not infer frame rate from screenshots or a leak-free lifetime from RSS alone.
