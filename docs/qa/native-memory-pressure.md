# Native memory-pressure reading

The System activity memory card previously showed active-use bytes and an installed-memory caption. It did not expose the kernel’s pressure status. The native reader now requests that separate coarse status alongside its existing Mach memory counters; active use and pressure remain independent values.

| Before | After | Why |
| --- | --- | --- |
| Memory amount alone leaves the workload state unexplained | Short normal/elevated/high pressure text with a small semantic dot | Give ordinary users a useful status without inferring health from RAM percentage |
| Installed capacity occupies the only small caption | Capacity is the chart’s full-scale byte value and remains in memory details | Make room for status without expanding the metric card |
| Missing pressure could invite an assumed healthy state | Unknown, combined, failed or wrong-sized reads remain unavailable | Show only a recognized current kernel value |
| Memory help has one general explanation | A short current-state explanation plus all existing breakdown rows | Keep detail available without a long tutorial |
| Different state descriptions can resize a popover | A reserved two-line description area | Keep the detail geometry stationary while readings change |

The implementation adds one read-only `sysctlbyname` call to the existing actor-owned two-second sampling path. It creates no new listener, timer, queue, process or retained kernel handle. Pressure is optional on SystemActivityMemory; old/synthetic callers default to unavailable. Current samples do not inherit a previous pressure reading. It adds no memory-clearing or process-control action.

Apple’s pinned [XNU implementation](https://raw.githubusercontent.com/apple-oss-distributions/xnu/f6217f891ac0bb64f3d375211650a4c1ff8ca1ea/bsd/kern/kern_memorystatus_notify.c) converts its internal pressure level into Dispatch flags before returning the read-only sysctl result. The accepted values are the SDK’s normal/warning/critical flags (1/2/4), rather than XNU’s internal enum values. Mapping is checked against the installed Dispatch SDK; unsupported or combined values are not guessed. The sysctl name is an undocumented, masked kernel interface, so availability is optional and this is not an App Store approval or future-macOS compatibility claim. No Apple/reference source implementation or asset is imported.

Apple’s [Dispatch memory-pressure documentation](https://developer.apple.com/documentation/dispatch/dispatch_source_memorypressure_flags_t?language=objc) describes those coarse states. This is a current kernel signal, not a reconstruction of Activity Monitor’s continuous pressure graph, an invented free-memory percentage, a full diagnostic or a cleanup recommendation. The chart continues to show active/wired/compressed usage with its capacity as the byte scale.

Verification will separately record SDK mapping/current-sample tests, native query comparison/cost, resource sampling, component readability/geometry and package provenance. Live GUI focus, trackpad behavior and frame pacing remain separate from offscreen renders.

## Final verification

App sources `5e759e4`, branch `feat/native-workspace`; the later probe-only `a026acd` consumes every timed return value outside the measurement window. Prepared **0.8.46 /292** contains the app change. The ordinary complete native suite passed **427 XCTest +232 Swift Testing =659 tests**, with the existing real-helper integration case gated out. SDK-flag mapping, unknown values and pressure independence/current-sample replacement are covered. The final release probe was compiled and executed after its result-consumption change; it does not change the packaged app.

The focused component run generated **44 captures**, including 28 new pressure captures. All four state labels and the explicit “in use” meaning were recognized in the native bitmaps at 900/1112 points and in both appearances. Process-scroll frames remain identical across pressure states. The memory guide stays the same size across states and below 420 points tall; the memory chart expands within the pane. Four reviewed unchanged images remain: [narrow dark workspace](images/native-memory-pressure-warning-900-dark.png), [high-pressure details](images/native-memory-pressure-guide-critical-dark.png), [expanded memory chart](images/native-memory-pressure-expanded-1112-light.png), [unavailable reading](images/native-memory-pressure-unavailable-900-light.png).

On this host, **10,000 warm release pressure reads** measured median **1.21 µs**, p95 **1.58 µs**, including clock overhead. Every returned value is consumed; all reported flag 2. One hundred bracketed direct-kernel comparisons agreed, with no observed bracket changes. This validates the exercised native read, not atomicity across future pressure transitions. No pressure was induced.

The full native activity reader was separately checked over **200 back-to-back release samples** after warm-up: median **2.85 ms**, p95 **3.63 ms**. File descriptors **4 →4**, Mach port names **31 →31**, host send references **2 →2**. The existing CPU-unit comparison against getrusage also passed. These are reader measurements; they do not establish the whole application’s leak behavior, resident memory, launch time, perceived motion or FPS, and they are not a before/after speedup claim.

The isolated QA copy was updated while closed, preserving its identity/environment and installer bytes. The normal 0.8.31 /277 process, Preview and installed 0.1.6 service were not restarted or replaced. The previous 0.8.45 /291 app remains byte-identical for comparison. The known live-window native pipe failure was not retried without a tooling-state change; actual focus/trackpad behavior and frame delivery remain open.

After every owned build/test/probe exited, **1,030,934,528 allocated artifact bytes (about 0.96 GiB)** were removed from identity-checked build, render and read-only research roots. This sums artifact st_blocks and is not a guaranteed physical APFS free-space delta. The final/previous/QA/normal bundles, current and previous fingerprints, installer bytes, closed QA and original process identities were checked again after cleanup. Unrelated `.agents` and `semantic-review` directories remain. No Go, web or API/wire logic changed, so previous Go/vet/race/helper cleanup checks were not repeated.

[Exact source, tests, release measurements, package, images and cleanup evidence](native-memory-pressure.json). Broader native UI refinement, reference feature parity, profiling, live QA and distribution remain active.
