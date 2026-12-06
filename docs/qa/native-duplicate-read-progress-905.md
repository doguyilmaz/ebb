# Reading two large duplicate candidates

Build 0.8.659 (905) reports when sampling starts and when whole-file comparison starts. During whole-file reads the helper publishes bytes actually read and the total size of the streams it plans to read. Both search modes show that progress inside their existing status area. Files already read completely during sampling contribute to the file count. Older helpers still display file counts. Progress updates during a phase are limited to four per second, with an additional update at each phase boundary.

## Packaged searches

The two signed helpers each searched a disposable home containing two independently created 3 GiB files with identical contents and sparse interiors. The test polled the saved-scan and selected-folder endpoints at roughly 15 ms intervals. On 904 the last observed sampling status remained until both whole-file reads finished. On 905 the test observed intermediate byte counts in both searches while the completed-file count was still zero. Completion reported 6 GiB read and the expected exact pair. Both files retained their identity, size and modification and change times. [Saved-scan read observations](../../dist/native/Comparisons/904-905/progress.html) · [904 samples](../../dist/native/Comparisons/904-905/904.json) · [905 samples](../../dist/native/Comparisons/904-905/905.json).

A separate run stopped each search after its first observed partial read. Elapsed time from sending Stop to observing the terminal state was 20 ms for the saved scan and 24 ms for the folder search. Each figure is a single local observation including polling. A Go regression cancels a real 3 MiB file during its first read and verifies that at most 1 MiB was read and no digest was returned. A virtual-clock test exercises the cadence and final byte count with two concurrent readers.

## Cost and presentation

Five alternating pairs of packaged folder searches used a separate fixture with 192 large inputs, 2,048 notes and three small reference files. The benchmark checked the expected 48 copies, their hashes and identities, the small reference match and the final source fingerprint. Median end-to-end time was 49.56 ms on 904 and 49.22 ms on 905. Median helper CPU time was 177.06 and 179.51 ms, respectively. Median lifetime peak physical footprint was 13.05 and 12.89 MiB. The timings describe warm local storage. [Resource samples](../../dist/native/Comparisons/904-905/resources.json).

The Go suite and race-enabled duplicate, app and server suites passed. The focused native run passed 30 XCTest and two Swift Testing cases. The mounted status control at 240 and 300 points shows the phase and quantity on separate, aligned parts of the same line, including a hash phase with zero completed files. [240-point partial read](../../dist/native/Comparisons/904-905/240-hash-500000000.png). Physical input frame pacing and remote-media cancellation latency remain unmeasured.
