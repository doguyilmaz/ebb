# Scan and review a read-only volume

Build **0.8.482 /728** keeps scan and file browsing available on verified read-only disks. The location picker groups the selected name and path together and explains that cleanup keeps the files there. It uses the same protection treatment for cloud folders explicitly marked by the service. Unavailable locations show their recovery guidance.

The cleanup planner and executor check the mount that holds the resolved parent directory. A read-only mount leaves the file in place with a specific review reason. The same check runs when executing an older review, including when a mount was writable while the review was prepared.

## Compare 727 and 728

Use a disposable APFS image with two files, then mount it read-only. Choose the mounted image or a folder on it, scan and review moving either file to Trash. Build 727 proposes the action with the file's size. Build 728 keeps the exact file and reports zero reclaimable bytes. The local gallery pairs the same read-only selection in both appearances. [Comparison catalog](native-comparison-catalog.md).

## Verification

An owned read-only APFS image supplied a valid scan identity. Its two files and saved scan fingerprints were checked before and after review. The writable control uses the same image mounted read-write. A separate approved-plan test switches the same image to read-only after review. The unbound scan version of that test isolates the executor's mount check from the existing bound scan identity check.

The 31 XCTest and three Swift Testing cases passed. Native picker renders use the same 740 × 548 pt panel and fixture. They check the read-only notice, distinguish a later disconnect and compare the footer controls across writable and read-only selections. The final 728 bundle passed deep, strict local signature verification, and its packaged helper matched the one used for the three APFS cases.

The 727 helper proposed Trash and 917,504 bytes for the read-only file. The 728 helper returned the same path with a kept reason and zero planned bytes. An execution attempt recorded one refusal and zero completed actions. On the writable mount it proposed the original 917,504 bytes. The separate remount replay approved a writable plan before the switch and reached the executor's read-only refusal. The files and both saved scan files matched their original digests in every case.

The full Go suite passed across 30 packages. Clean, server, storage and volume also passed with the race detector. The Linux arm64 volume tests cross-compiled.

## Review preparation latency

Both signed helpers prepared a 512-file scoped review on local writable APFS. Each review matched its exact path set and byte total and was discarded without execution. On the same arm64 Mac running macOS 26.7.1 on AC power, there was one warmup pair followed by eight measured pairs, alternating the starting build.

| Review preparation | 727 | 728 |
| --- | ---: | ---: |
| Median | 52.654 ms | 52.555 ms |
| Observed range | 50.815–54.110 ms | 51.761–53.766 ms |

The median paired difference for 728 was +0.678 ms, within a range of −2.349 to +2.561 ms. The harness checked all generated file bytes after the runs. [Raw samples](native-read-only-volume-728-review.json).

The Mac session was locked. Layout verification comes from mounted native panels. Physical media, network volumes and live cloud providers still need their own checks.
