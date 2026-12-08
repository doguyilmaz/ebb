# Native app library freshness — 0.8.39 /285

Source `e9af286` updates the existing live Library when its application locations change, while keeping the native list and inspector in place. It also fixes two reproduced scroll conflicts and an unrelated fixture-readiness failure. The overall product goal remains active.

## Product behavior

Library keeps its current rows while it quietly rereads metadata. A small status control occupies a fixed place beside the app count; it opens the location list, automatic-refresh status and any read issues. Normal, refreshing and failure states keep the same toolbar and content frame. Long error details start collapsed; their retained input is capped at 8 KiB, with a shortened-message note when necessary. Manual Refresh remains available.

Observation belongs to the Library page task. Switching to Updates, the disk-scan inventory, another section or a replacement connection retires it. It does not enable a persistent background service or send notifications. Returning to Library starts observation and requests a fresh read to close the gap after the previous catalogue snapshot. There is no full disk scan on this path.

Each invalidation waits while the workspace is inspecting an app, making a change, loading another page result, choosing an app or presenting a removal review. An interlock that appears during a read defers its publication. Current readiness resumes a retained request even if a short operation settles between UI updates. A burst retains one pending invalidation, rather than creating a task or metadata request for each file event.

Old responses cannot replace a newer manual refresh, chosen-path set or connection. Quiet refresh only accepts a complete response for the requested catalogue locations. An incomplete read retains the previous list and exposes the issue; an absent row in that response is not treated as a removed app. Unchanged metadata retains the same ordered native-list snapshot. Updated metadata for the selected app expires its previous removal context and requires another check. The existing helper's independent planning/execution proofs remain in force.

## Presentation and scrolling

The Library presentation is now a separate component from page-owned observation and intake. This keeps content rendering independent of subscription startup/shutdown. Library, Updates, disk-scan size browsing, search, chooser/drop/Open With intake, exports and app/file actions remain.

| Before | After | Why |
| --- | --- | --- |
| A live catalogue stayed cached until manual Refresh | Native folder invalidations request a quiet metadata read while Library is open | Reflect Finder changes without another click or a full scan |
| A changed row order scrolled back to the selected app | Source refresh retains the visible app path and its row offset | Preserve what the user is reading, including an offscreen selection |
| A pending restored viewport could override a later explicit selection | Explicit search/sort/mode navigation cancels passive restoration | Keep deliberate navigation in control |
| Every equal catalogue rebuilt and reloaded the list | Equal metadata retains the ordered snapshot and records completion separately | Avoid repeated row work while keeping read feedback current |
| Coverage and failed background reads had no compact entry point | A fixed status control opens exact locations and local issues | Explain scope without expanding the main layout |
| A long error could dominate the status panel | Short status, collapsed details, fixed panel and small native scroller | Keep recovery and locations readable |

The existing 330-point list uses reused 66-point AppKit rows. Refresh preserves the top visible app and intra-row offset. Search, sort and live/disk-scan changes carry their own context, retaining the prior behavior of bringing the chosen result into view. The passive restoration is explicitly cancelled before that navigation. Ordinary running-status updates still avoid table reloads.

## Native observation and limits

The runtime uses public FSEvents on an owned serial utility queue. [Apple's dispatch scheduling API](https://developer.apple.com/documentation/coreservices/1444164-fseventstreamsetdispatchqueue) and [lifecycle guide](https://developer.apple.com/library/archive/documentation/Darwin/Conceptual/FSEvents_ProgGuide/UsingtheFSEventsFramework/UsingtheFSEventsFramework.html) were checked. Stop, invalidation and release execute on the owner queue; explicit stop awaits them. The framework retains an immutable receiver, never the UI state or session. Releasing the observation stops its stream even if the change sequence is separately retained. Task cancellation finishes and drains the observation.

Inputs are bounded to 128 plain absolute locations, 4,096 UTF-8 bytes per location and 65,536 bytes total. Locations resolve off the main actor. Covered descendants are deduplicated, including missing paths already covered by an observed ancestor. Unavailable or offline directories are omitted explicitly; wholly unavailable observation falls back to manual refresh. The visible catalogue's locations and chosen app paths define this scope; the entire home or disk is not substituted as a fallback.

The stream starts from now, requests file/root notifications and a 0.5-second coalescing latency. That is a request to macOS, not a delivery-time guarantee. Ordinary non-app file activity is ignored; bundle changes, immediate vendor-folder structural changes and root/drop/recovery flags invalidate the catalogue. Large or unexpected callback batches also request a fresh catalogue. At most 4,096 callback entries are inspected; paths above the retained parsing bounds cause invalidation instead. Only a one-slot typed invalidation leaves the callback. Individual event paths, contents and event history are not retained or sent to the helper. The subsequent request uses the existing catalogue locations, not raw event paths.

[Root-change notifications](https://developer.apple.com/documentation/coreservices/kfseventstreamcreateflagwatchroot) and dropped-event recovery are advisory. They are not proof that an app was uninstalled, that the complete Mac inventory is known or that related data is exclusively owned. Missing roots not covered by an ancestor and alias changes outside observed roots may require manual refresh. In-flight filesystem/Launch Services/framework calls cannot be preempted. Real network volumes, cloud-provider locations, permission prompts and older macOS behavior still need live verification.

## Verification

The final full suite passed **370 XCTest +227 Swift Testing =597 functions**, recorded in `/tmp/ebb-native-291-swift-tests-final-verified.log`. This includes unchanged app selection/choice, Updates, native list virtualization, running-status, app inspection, removal, process ownership and other workspace checks.

New cases cover a real FSEvents callback for an exclusively owned temporary app folder, explicit stop and owner release, missing/covered paths, invalid and cancelled opens, event filtering, burst coalescing, readiness deferral, cancellation, partial reads, identical snapshots, newer manual reads, replacement connections, mid-read interlocks and retirement of changed selected-app approvals. The native fixture's target is never launched. The injected 10,000-invalidation test performs the first held read and one additional read; it is not a benchmark of 10,000 native filesystem events or whole-app performance.

The added viewport test failed before the correction: an unrelated inserted app moved the viewport to 272 points instead of retaining the expected 4,695-point anchor. It passes after the fix. Its explicit-navigation assertion then exposed an older pending restoration overriding the chosen result; cancelling that restoration makes both assertions pass.

A full run also exposed a pre-existing Homebrew launch-guard fixture deadline counting time spent waiting for its MainActor monitor setup. Concurrent component renders kept that actor occupied before the child operation had started. The fixture now receives an explicit operation-entry signal before starting the existing PID-readiness deadline. Product deadlines and assertions were not weakened. Another newly added check inherited a persisted search filter; new preference-using fixtures now own isolated suites and remove them afterward. These test-setup failures are not reported as product vulnerabilities.

Twenty-four final component renders cover watching/refreshing/partial/failure states in light/dark, 900/1112-point Library panes and 430×420 status panels. The pane list frame and panel scroller frame stay fixed across these states. Early renders accidentally allowed page lifecycle to stop the injected example state; final renders exercise the actual presentation component separately and assert that the requested state remains active. Sixteen obsolete trial images were discarded. Four final inspected examples remain: [light pane](native-app-library-freshness-light.png), [dark partial pane](native-app-library-freshness-dark.png), [collapsed error details](native-app-library-freshness-details.png), [partial-read status](native-app-library-freshness-partial.png).

These nonvisible AppKit/SwiftUI hosts and owned-folder callbacks do not establish live pointer/keyboard/trackpad behavior, disclosure interaction, FPS, perceived smoothness, cold real-app latency or whole-application leak freedom.

## Package and cleanup

Prepared `dist/native-refined/Prepared/0.8.39-285/ebb Refined.app` and the closed private QA copy passed strict deep signature verification. The exact helper passed native integration, signed-app inspection/reset/removal/Undo, handoff and Demo service-review probes. Go/web source did not change, so those suites were not repeated; embedded web assets were rebuilt with version 0.8.39.

Normal 0.8.31 /277, Preview and the installed service kept their observed PIDs and the normal target kept its fingerprint. QA identity, environment and installer bytes were preserved. The latest live UI attempt again returned `Sky Computer Use native pipe startup failed`; QA remained closed. No real user app was removed, launched or modified in this verification.

After owned jobs drained, **959,647,744 measured allocated artifact bytes (about 915 MiB)** were removed from the identity-checked build and temporary-render roots. Measurements were persisted before deletion and each completion was recorded. Prepared comparisons, private QA, four inspected PNGs and small logs remain. Foreign compiler activity was preserved; overall disk free-space movement is not wholly attributable to cleanup.

This completes visible-Library freshness, not Sentinel-style background removal review. Optional background observation, trusted disappearance history, distinguishing moves/reinstalls/other copies and freshly measured review of data for an already absent bundle remain separate required work. No complete reference parity, zero-leak, full security-audit or Mac App Store readiness claim is made. [Exact evidence, hashes and remaining limits](native-app-library-freshness.json).
