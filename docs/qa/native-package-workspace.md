# Native package workspace — 0.8.27 /273

Storage insights → Packages now keeps a searchable native package list beside a separate inspector. Project dependencies and Bun cache records share one workspace with explicit source filters, size/name/copy ordering, recorded versions and project locations. The flow chart, owner/kind breakdown and in-pane chart expansion remain available. No cleanup feature, server API or scan data is removed.

## Reproduced behavior

The original component renders show a single long disclosure stack, no visible version data for project dependencies and a blank Packages page when inventory is unavailable/loading. Six actual EbbClient/URLSession transport checks establish the loading behavior: five functions fail with six assertions. A held package read prevents an already-available graph from publishing, and the reverse dependency also occurs. A package failure discards a successful graph and raises a global error; a graph refresh failure raises a global error despite retained data. A retired connection can publish its held graph. The one-second held-response observation establishes the dependency; it is not a measured latency percentile. Leaving the page already cancels the old read correctly.

## Changes

Each source/package read publishes its own result, error and ready/loading state. One response no longer waits for the other. Errors stay beside their insight with bounded selectable Details and Retry, and known results remain browseable during refresh/failure. Completion checks both the captured connection and page request; caller cancellation, page retirement and stop retire loading feedback. Partial initial success does not mark the entire page loaded. Native shutdown now uses the existing page-cancellation owner rather than cancelling only its task.

The list uses AppKit reusable cells, native selection and a small overlay scroller with a reserved content gutter. Search covers the name, versions and reported project locations in memory; it sends no extra request or file read. Project/cache entries with the same name have separate identities. A selected package and project survive sorting and a matching inventory refresh; a changed inventory preserves the top visible package and within-row offset. Changing search/source/order deliberately starts the new list at the top.

The inspector shows total package bytes, copy count, a version summary and every recorded version in a bounded selectable surface. Its native location list keeps the project name and full-path tooltip separate; Explorer, Finder and Copy path are explicit actions. Enter/double-click and context menus use the represented location; generation checks reject retired/disabled/detached actions. Teardown removes native delegates and captured action callbacks. This is specific lifecycle coverage, not a claim that the entire app can never leak.

| Before | After | Why |
| --- | --- | --- |
| All package disclosure rows share one long eager stack | Native reusable package rows and a separate inspector | Keep the list available while reading one package |
| Truncated project paths sit inside expanding disclosure groups | Readable native location list with explicit Explorer/Finder/copy actions | Browse a package without unexpectedly navigating away |
| Project version data exists but is not shown | Version summary and bounded selectable full-version details | Keep every returned version accessible |
| Inventory can produce an entirely blank page | Reading, empty and local unavailable states | State what the app knows |
| Graph and package metadata wait for each other | Independently published results, local error/retry | Keep available results usable |
| Held source response belongs to a retired connection | Captured-client/page checks before publication | Do not publish into another connection |
| Loading/error text can consume variable space | Fixed header status area and stationary content panes | Keep search, list and inspector in place |
| Existing 200-entry/20-location caps are implicit | Explain coverage in the list/footer | Avoid implying an exhaustive dependency inventory |

The server still reports up to 200 of the largest project packages and 200 Bun-cache entries, up to 20 project locations per project package and a bounded 3,000 metadata reads. All returned entries, locations and versions remain accessible. Copies can exceed distinct project locations. The totals describe the scan, not the sum of only visible filtered rows. Package update/uninstall and exhaustive dependency discovery remain separate work. The established ebb palette, system font and custom navigation remain; the generic design skill's landing-page/font suggestions are not adopted.

## Verification

Eight loading tests and ten Swift Testing behavior/layout functions pass in the focused final run. They include a 2,002-entry dataset and search of the final supplied record, version/project matching, source identity, filter reset, selection preservation, native cell reuse, stale represented menu paths, disable/teardown and retained-view callback-owner release. An inventory reorder inserts a new largest cached record above the reading anchor and retains that package's within-row offset with a 64-point index adjustment.

Forty-six nonvisible component renders cover eleven page states at **1112×704** and **900×704** in both appearances, plus the **390×340** full-version surface. Package list geometry is constant across normal/long/cache/empty/cached-error/refreshing/no-match states: **(0,293,478,366)** at 1112 points and **(0,293,410,350)** at 900. Two implementation-time visual issues were caught and corrected: the segmented picker's visible label wrapped into a narrow column, and the first 900-point draft left less than 200 points for package names. The final fixed header and wider list pass the geometry checks. Every returned row is retained while fewer than 30 cells exist in the 460×480 large-list fixture; this is virtualization evidence, not an FPS measurement.

Retained examples: [packages](native-packages-light.png), [long names](native-packages-long-dark.png), [narrow layout](native-packages-narrow-light.png), [Bun cache](native-packages-cache-dark.png), [cached read failure](native-packages-cached-error-dark.png), [reading](native-packages-loading-light.png), [independent failure](native-packages-read-error-light.png), [versions](native-packages-versions-dark.png), [preserved flow chart](native-sources-flows-light.png).

The complete native release suite passes **242 XCTest +159 Swift Testing functions (401 total)**. The exact packaged helper passes native integration, foreground-process handoff and Demo service-review checks. Candidate and closed isolated QA copy pass strict deep ad hoc signatures. The preserved 7 MiB installer fixture remains byte-identical. [Machine-readable evidence](native-package-workspace.json) records exact hashes, results and logs. No Go or TypeScript source changes are part of this wave. Prior full Go/web verification remains recorded against the previous unchanged sources; the embedded web production bundle is rebuilt with 0.8.27.

## Limits and preservation

Live computer use still fails with **Sky Computer Use native pipe startup failed** and **The browser access host is unavailable**. The images above are nonvisible AppKit/SwiftUI component renders. Live pointer/keyboard traversal, popover placement, trackpad behavior and perceived smoothness remain unverified. No cold-start/FPS, full-lifetime leak freedom, exhaustive security/feature parity or App Store readiness claim follows from these checks. Installed app/service, comparison app and private fixture files are preserved. After every job exits, **1118.16 MiB allocated** of owned SwiftPM and temporary render files are removed. Free space changes from 40.34 to 41.44 GiB during that cleanup observation. Selected evidence, runnable packages, private fixtures and embedded web assets remain; no global/user cache is cleaned.
