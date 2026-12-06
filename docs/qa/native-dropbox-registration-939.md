# Moved Dropbox folders · 0.8.693 (939)

Dropbox records the paths of its personal and business accounts in a local settings file. Build 939 uses those paths when showing scan locations, projecting the saved scan into Browse, and checking cleanup targets. Selecting a folder still verifies its filesystem identity. A registered folder and its descendants are kept. Selecting an enclosing folder for removal also keeps the registered folder in place. [Dropbox documentation](https://help.dropbox.com/installs/locate-dropbox-folder).

Two signed helpers ran in isolated homes. Each scanned the same fixture before a Dropbox account was registered there. Build 938 omitted the moved folder from the picker, showed the selected file as eligible, and approved the pending review. Build 939 listed the folder, bound its selection, marked the file in saved Details, kept it in a fresh review and returned HTTP 409 for the pending approval. Both runs preserved the file and its neighbor byte for byte. [Paired results](../../dist/native/Comparisons/938-939/review.json) and [replay](../../dist/native/Comparisons/938-939/verify.py).

The signed helper also discovered a registered folder on a disposable APFS image mounted outside the fixture home. The selected folder had a verified object identity. After eject, the row disappeared and selection with the saved identity was refused. A read-only remount made the protected row available again with the original bytes intact.

The app regression also starts with an approved plan, registers the new location and attempts execution. Zero files move. A separate local file in a similarly named sibling directory can still go to Trash and return from its receipt.

The settings reader bounds content at 64 KiB, rejects special files and aliases, verifies the opened local file and checks its version again after reading. A FIFO fixture exposed a blocking metadata open. Nonblocking opens now cover that step too. If an account registration cannot be verified, cleanup holds actionable files pending verification. The location catalogue records a discovery issue. Disconnected or network paths keep their lexical protection and automatic catalogue discovery skips them.

The macOS registration microbenchmark covers a local settings file naming an unmounted external folder. Each iteration rereads settings and consults current mount data. A temporary kernel buffer can be reused between checks. The final three M2 Pro runs took 0.14–0.23 ms per registration check and allocated roughly 10 KiB per check. Browse reuses the result across its rows. These measurements concern registration checks alone.

The signed app launched with an isolated saved workspace containing 28 fixture files. After a warm-up, the measured launch reached the mounted workspace in 360 ms with warm OS caches. During the five-second idle sample, physical footprints were 38.1 MiB for the app and 8.3 MiB for the helper. CPU time over that interval was 13.9 ms and 0.89 ms respectively. Source fingerprints matched after exit and the helper quit with the app. Long-session behavior and physical input latency require separate measurements. [Launch sample](../../dist/native/Comparisons/938-939/launch.json).

The mounted location picker displayed the registered folder name, cleanup boundary and Dropbox source in both appearances. All 41 focused macOS tests passed. The Go suite passed in 30 packages with tests, and the race runs covered storage, volumes, filesystem walking, cleanup, app and server. The CLI also cross-compiled for Linux arm64.

Actual signed-in Dropbox eviction, resynchronization, physical media removal and other providers’ custom account formats remain open.
