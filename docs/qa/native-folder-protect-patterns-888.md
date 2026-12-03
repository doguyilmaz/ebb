# Protection patterns inside reviewed folders

Build 888 checks for actual matching entries when a wildcard starts above the folder selected for removal. For example, with `~/Applications/**/payload.bin` on the protect list, Apps shows the relative file name inside a matching bundle. The bundle stays out of the selection and a separate cache can still be reviewed. The macOS reader visits directory metadata, checks directory identity and volume boundaries, and treats symlinks as leaves. A directory that cannot be verified stays in place.

An ordinary cleanup plan checks the folder before offering an action. Its executor checks again against the reviewed directory identity before moving or deleting the folder. In the test fixture a matching grandchild appeared after approval. Both Trash and permanent deletion refused the action, identified the matching file and left the whole folder intact. A link to a different folder containing a matching file did not block the original review.

## Verification

The signed helper passed 19 checks in an isolated home. Its live app inspection identified `Contents/Resources/payload.bin` inside the fixture app, kept a separately protected preference, and allowed the cache-only review. It completed the fixture’s removal and undo checks after the rules were restored. The helper exited and its fixture was removed. The desktop executable matches build 887 after stripping the two bundle signatures from comparison copies. [Packaged results](../../dist/native/Comparisons/887-888/inspection.json).

All 30 Go packages with tests passed. The app, application discovery, cleanup and filesystem walk suites passed with the race detector. The Linux arm64 cleanup test binary compiled. Runtime checks used macOS on Apple M2 Pro.

With 1,024 entries in one local folder and five runs per case, a recursive wildcard with no matching child took about 2 ms per check. A rule rooted in another directory and a rule matching immediate siblings both skipped enumeration and took about 1.5 µs. Matched entries let the check stop early. [Benchmark output](../../dist/native/Comparisons/887-888/protection-benchmark.txt).

The check observes the filesystem at review and execution. It does not lock out concurrent writes by other applications. Real provider disconnection and long-session resource use remain separate verification items.
