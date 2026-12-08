# Cleanup picker lifetime follow-up — 0.5.1 / 214

The restricted release-process report was followed with the same app binary in a QA-only bundle carrying `get-task-allow` and allocation stack logging. The actual comparison package never received those settings. Each run started in the same generated home, with the same scan and its own helper.

| Workload | 0.5.0 / 213 picker tag cycles | 0.5.1 / 214 picker tag cycles |
| --- | ---: | ---: |
| Initial overview | 0 | 0 |
| 20 page changes excluding Cleanup | 0 | — |
| Then 5 Cleanup visits, leaving the page each time | 4 | 0 |

[Measurements](native-picker-memory-comparison.json) include the broader diagnostic counts and instrumentation settings. The observed cycle traversed SwiftUI's tag projection, a `ForEach` of integer indices, its selection binding and a location for `FindingsState.safety`. The source component used that exact shape. The control is now an AppKit segmented control; its representable explicitly clears the target/action and selection binding when dismantled. All four safety choices remain available.

| Before | After | Why |
| --- | --- | --- |
| Recreated tagged SwiftUI picker retained tag/binding cycles after leaving Cleanup | Native segmented control with explicit binding teardown; the repeated workload reports zero such cycles | Keeps the same filter while giving its native lifetime a clear boundary |

75 release Swift tests passed, including native segment selection and selection-owner release. Native UI observation confirmed the App-generated filter changes the visible groups and byte total. This control's follow-up screenshots were inactive-window screenshots, so they are not presented as active keyboard-focus validation.

The same workload still reports some system XPC and accessibility allocations. Their allocation stacks lead through AppIntents/LinkServices and accessibility machinery; this pass does not establish an application-owned retain cycle for those objects or prove they are all harmless. Therefore the result is specific to the picker cycle, not a zero-leak certification. Allocation logging substantially changes RSS; the instrumented RSS figures are not compared with ordinary release memory use.

After collecting the minimum evidence, QA was quit, its allocation/debug settings removed, and the full memory graphs deleted. Only compact measurements and these notes are retained in the repository.
