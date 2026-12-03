# Leaving and returning to an app file check

Native 0.8.663 (909) prepares a path-to-row index while building the file report off the main actor. Leaving Library records the selected files using that index. Returning compares those files with the new observations and explains any that dropped out. An idle inspection no longer publishes another idle state to the entire window when changing tabs.

The lookup verifies the UTF-8 path, including when two filesystem spellings share a Swift dictionary key. A row with a different spelling cannot inherit a prior selection, even when the display name, size and revision match. Eligibility and inspection identity still apply at review time.

## Main-thread work and visible response

The controlled fixture built a report with 4,096 file locations, selected rows 1,800 and 4,095 and invoked the same Library → Updates action used by the native control. The test returned to Library and checked that precisely those two selections survived. A release XCTest timed the synchronous action. Nine measured departures followed the first iteration.

| Median | 908 | 909 |
| --- | ---: | ---: |
| Main-thread departure with two saved choices | 0.424 ms | 0.071 ms |
| Click to visible Updates content | 84.3 ms | 87.2 ms |
| Click to visible Library content on return | 66.4 ms | 61.1 ms |

The last two rows come from a separate 128-app fixture captured through ScreenCaptureKit. A visible content change required at least 1% of the sampled workspace pixels to change by more than 24 channel levels relative to the previous frame. Each value is the median of six visits per build. The fixture used a saved scan and a live app library. The overall Updates transition showed no improvement at this scale. Further timing should isolate construction and layout of the Updates page. [Raw click and main-thread samples](../../dist/native/Comparisons/908-909/samples.json).

Two foreground runs alternated the signed packages, reversing the initial launch order for the second run. Both used three measured launches per build, a separate warm-up and two navigation circuits per launch. All 96 measured clicks verified the intended destination and stable window bounds. The benchmark checked that the helper exited after each quit and the disposable fixture retained its fingerprint. A floating window covered the first display, so the owned benchmark windows ran on the second display with the visibility checks enabled. A separate release test build was compiling during capture.

On the run with pixel measurements, median desktop CPU time across the two circuits was 2.29 s on 908 and 2.26 s on 909. The median of the highest sampled resident memory per run was 153.0 and 152.8 MiB. These are short navigation sessions. Physical frame pacing in long sessions and large real inventories remains open. [First launch order](../../dist/native/Comparisons/908-909/secondary.json.gz) and [reversed order with workspace pixel measurements](../../dist/native/Comparisons/908-909/reverse.json.gz).

## Verification

The optimized native test run passed 70 XCTest cases and 22 Swift Testing cases. New tests cover rapid tab changes with no pending inspection, sparse draft restoration and rejecting a byte-distinct path before selection or carryover. Existing tests cover failed retirement, app re-entry and updated package results. The signed 909 helper also completed all 19 isolated inspection and removal checks, including Trash and Undo. [Packaged removal checks](../../dist/native/Comparisons/908-909/removal.json).
