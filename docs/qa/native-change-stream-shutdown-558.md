# Change-stream ownership during scan replacement

Build **0.8.312 /558** waits for active and replaced FSEvents streams to clean up before the engine releases its state directory. A newly published scan can start monitoring immediately. A delayed request follows the current snapshot when its root still needs a stream.

The 556 verification found a fence directory still in use during selected-folder test cleanup. A controlled regression held the replaced stream inside its cancellation callback. Before the fix, the shutdown channel closed while the callback was held. The fixed path cancels the monitor and joins both streams before closing the channel. A second controlled test holds the shared baseline read and confirms that the shutdown channel stays open until the read exits. Shutdown retires the pending monitor startup.

The intermediate 557 package added the drain and rejected delayed requests from earlier scans. Its first-stream regression reproduced a missing watcher when a newer snapshot was published before initial monitoring. The 558 fix uses the current root and cursor when a stream still needs to start. An earlier request leaves an existing stream on the current root alone.

## Verification

- All 30 Go packages passed in the serial run, and `go vet ./...` and the App, FSEvents and Server race suites passed. The three new regressions, live selected-folder refresh and saved-root watcher replacement passed 16 repetitions with the race detector.
- The signed 558 helper completed eight alternating bound full scans in each of three isolated APFS runs. Each run observed a real marker directory before shutdown, an empty marker parent after helper exit and matching hashes for all four source files.
- The bound scan smoke verified root replacement refusal, preservation of the earlier snapshot and both source directories, and recovery after explicit reselection. The Swift native integration runner passed with the same helper, including concurrent launcher ownership, Trash and byte-for-byte Undo.
- The 558 package passed strict signature verification. The stored executable, helper and property-list hashes for 556 and 557 matched.

## Selected-folder refresh timing

The paired 24,000-folder fixture first ran both helpers on the same APFS source. Each helper ran first in six of 12 pairs. The first request's median was 120.23 ms in 556 and 103.52 ms in 558. The second request's median was 52.74 ms in 556 and 48.01 ms in 558. Both helpers updated one folder, and their published counts, allocation and changed-file details matched. The order dependence prompted a second measurement with one helper running at a time.

In the second measurement, each run started an isolated helper, made a full saved baseline and warmed the journal with an unmeasured edit. The fixture then timed one new edit after the journal reported the folder. Helper order alternated across 12 pairs. All 24 measured scans stayed incremental and read exactly one folder. Each helper reported 24,001 files and the expected allocation, and the edited payload matched its authored bytes.

| Measurement | 556 | 558 |
| --- | ---: | ---: |
| End-to-end median | 131.37 ms | 133.88 ms |
| End-to-end range | 118.92–249.90 ms | 119.78–153.78 ms |
| Tree walk median | 0.519 ms | 0.523 ms |

The isolated end-to-end medians differ by 2.51 ms, within overlapping observed ranges. The figures cover a warm, single-folder edit to a local APFS source.
