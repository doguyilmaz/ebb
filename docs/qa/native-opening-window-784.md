# Place the opening window at its final size

In build **0.8.537 /783**, the main window first appeared at a reduced size and moved while AppKit brought it to the front. Build **0.8.538 /784** disables the main window's automatic ordering animation when its native host attaches. SwiftUI still places the window, the opening mark animates inside it, and the existing transition to the workspace uses the user's Reduce Motion setting. AppKit applies the ordering preference when this window closes as well. [AppKit window animation](https://developer.apple.com/documentation/appkit/nswindow/animationbehavior-swift.property)

The launch probe's `--observe-window` mode records on-screen WindowServer bounds and the app's uptime markers without making Accessibility queries. On Mac14,9 and macOS 26.7.1, three measured pairs followed one warm-up per build on both an empty profile and a 28-file saved scan. All eight 783 launches showed eight or more frame changes after the first observation. All eight 784 launches started and remained at 1380 × 900 points for the three-second observation window. The disposable files and saved scan fingerprints matched and the owned helpers exited at quit.

| Median of three measured launches | 783 empty | 784 empty | 783 saved | 784 saved |
| --- | ---: | ---: | ---: | ---: |
| Process start to first observed window | 228 ms | 213 ms | 219 ms | 238 ms |
| First observation to last change in bounds | 201 ms | 0 ms | 203 ms | 0 ms |
| Process start to engine connection | 251 ms | 244 ms | 241 ms | 260 ms |
| Process start to workspace mount | 303 ms | 300 ms | 307 ms | 327 ms |

The shorter geometry settle is distinct from engine and workspace readiness. The first-window result moved in opposite directions across the two fixtures. The first 784 warm-up also reached Swift at 557 ms before subsequent runs moved into the usual range. A separate instrumented 783 launch recorded 179 ms in AppKit scene connection, with 104 active main-thread samples in that interval. Window creation and placement appeared in 40 and 22 samples respectively. The status item appeared in eight samples and the opening mark in one. Distribution-signed startup and compositor refresh pacing are still open.

The independent foreground check used `NSWorkspace.openApplication` with one observed pair after warm-up. Both 783 launches enlarged the first visible window. Both 784 launches held their first observed frame through the ready workspace. Each run went from Storage through three image previews and a comparison change in Duplicates, then returned to Storage. All 24 actions reached their exact target in an uncovered foreground window with the same bounds before and after the action. [Foreground observations](../../dist/native/Comparisons/783-784/foreground.json)

Fifteen focused XCTest cases passed. The attached-window test checks its frame and ordering setting. The mounted 1200 × 740 renders verify fit without scrolling in both appearances. The layer test verifies that the rings stop when motion is disabled or the view is detached. Both retained bundles passed strict deep signature verification.

[Comparison and appearance renders](../../dist/native/Comparisons/783-784/opening.html) · [Raw geometry and startup markers](../../dist/native/Comparisons/783-784/window-geometry.json)
