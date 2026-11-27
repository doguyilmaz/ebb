# Keep earlier app files visible while checking again

Build **0.8.483 /729** shows an app's last verified file list and check time when the app is reopened in the live library. A fresh check starts through the normal service path. The earlier rows and selections are readable while the check runs. The new report must verify each selection before allowing a removal review.

The earlier file list belongs to the same helper connection, observed app revision and chosen folder scope. The client retains up to three results with a combined budget of 256 report entries. A changed catalogue, service recheck request, successful file operation or connection restart retires the relevant earlier results. Helpers that do not supply a metadata revision retain their existing live-check route.

## Compare 728 and 729

Open the live Apps library and let a file check finish for an installed app. Select a cache folder, open another app and return to the first one while its check is pending. On 728 the sizes and list are blank while the check runs. On 729 the previous result time, sizes and exact selected cache are visible. Changes to the selection and removal become available when the new check finishes.

The gallery uses **Archive Studio** and **Second** as fixtures. It shows the same native detail pane in both appearances with the new check held. [Comparison catalog](native-comparison-catalog.md).

## Verification

The mounted controls show the earlier check time and file list. The outline refuses selection edits and the store refuses the earlier removal request. A completed check supplies a different inspection ID and keeps the unchanged selected file. Ownership tests cover a changed app revision, a different chosen folder scope, a new service connection, a catalogue replacement, a refused proof and a file operation. The object-lifetime test verifies that the oldest retained inventory is released when a fourth app completes, and that clearing history releases the remaining earlier inventories.

The selected suite passed 74 XCTest and 19 Swift Testing cases. Both packaged helpers passed the owned app inspection, review, reset, removal and Undo probe. Its 17 checks include the matching metadata revisions, exact related paths, shared-file protection and byte-for-byte Undo. The 16 timed inspection steps on the 729 helper took 31.9–58.9 ms across the probe's different scenarios.

## Startup and idle observations

The same 16,800-file saved scan ran on a Mac14,9 with macOS 26.7.1, local APFS and AC power. Two measured pairs alternated the starting build after one warmup per build. Each launch started fresh app and helper processes with warm OS caches. Counters were sampled over eight seconds after startup settled.

| Observation | 728 | 729 |
| --- | ---: | ---: |
| Workspace mounted, observed range | 342–352 ms | 368–500 ms |
| Folder map mounted, observed range | 441–451 ms | 467–608 ms |
| Engine connection interval, median | 66.79 ms | 119.16 ms |
| Workspace mount after connection, median | 51.99 ms | 53.83 ms |
| Desktop idle CPU time, median | 16.38 ms | 20.71 ms |
| Desktop idle physical footprint, median | 40.85 MiB | 41.52 MiB |
| Desktop idle RSS, median | 111.54 MiB | 117.01 MiB |
| Helper idle CPU time, median | 2.43 ms | 0.99 ms |
| Helper idle physical footprint, median | 11.17 MiB | 11.54 MiB |

The workspace mounted 26–148 ms later on 729 in these two pairs, with most of the median difference before the workspace mount. The harness verified the saved fixture afterward and confirmed that each helper exited. [Raw observations](native-app-earlier-checks-729-resources.json).

The Mac session was locked. The paired resource run covers opening Storage and a short idle interval. Repeated live Apps navigation, its resource profile and display frame timing remain open. The history eviction evidence comes from the focused object-lifetime tests.
