# Recheck the recorded location after a mount or wake

Build **0.8.511 /757** rechecked a saved location after a mount only when ebb had already recorded a disconnection or another recoverable issue. The chooser also ignored a mount at an already listed path, even when it had prepared a scan at that location. Without the earlier eject event, the app could continue presenting an older choice until the next service check.

Build **0.8.512 /758** checks the recorded identity when the saved path falls within a newly mounted volume, even when the last check had succeeded. A replacement remains a changed location and the saved result stays readable. If the original identity later returns, the app clears the issue and restores live directory reads. The saved scan and checked paths survive both transitions.

The picker retires a prepared or in-flight selection affected by a mount. Its previous list stays visible during refresh. A different identity clears the old choice. macOS wake events also retire any earlier check and refresh the saved-source proof and an open picker. These are event-driven metadata reads.

## Native regression tests

The previous client failed three scenarios reproduced with controlled NSWorkspace events and held service replies. A matching mount without a prior eject left the saved location unchecked. An already listed volume kept the prepared picker selection. A wake left a pre-sleep check active. The updated runtime validates the matching mount and retires both stale checks. An unrelated mount leaves the saved location alone. The wake test uses an online-only service response and verifies the recorded scan and draft are preserved.

All 75 focused tests passed across the bound-scan, connection startup, storage picker, and folder-duplicate suites (50 XCTest and 25 Swift Testing). The same three scenarios fail against the previous production code.

## Prepared app and APFS helper verification

The locally signed 758 bundle passed strict, deep signature verification. The packaged helper passed all seven bound-scan, duplicates, and review smoke checks.

Both packaged helpers were run in separate temporary profiles with two owned APFS disk images. Each run scanned the original image, detached it, mounted the other image at the exact same path, and reattached the original. The bare mount directory was detected as a changed identity. With that empty directory removed, the 758 run also reported the absent path as unavailable. The replacement image was refused and the original identity was accepted again. Both fixture trees and the saved scan files retained their bytes and no review or file operation was created.

The APFS checks exercise the packaged helper. The native tests supply the mount and wake notifications and the online-only reply. Physical wake, removable devices and live iCloud, Google Drive, Dropbox and MEGA sessions remain open.

[Controlled comparison](../../dist/native/Comparisons/757-758/storage-recheck.html) · [APFS and smoke results](../../dist/native/Comparisons/757-758/verification.json)

## Startup and short idle resources

Three measured pairs followed one warmup per build, with alternating order, fresh app and helper processes, warm OS caches and the same 28-file saved scan. The probe ran on Mac14,9 with macOS 26.7.1 and used in-process milestones without Accessibility polling. It collected CPU time and memory separately for the desktop and helper over five idle seconds.

| Measurement | 757 | 758 |
| --- | ---: | ---: |
| Workspace mount, median (range) | 510.5 ms (505.7–527.8) | 556.4 ms (361.6–772.4) |
| Folder map mount, median (range) | 648.6 ms (633.4–676.4) | 706.3 ms (496.2–941.4) |
| Desktop idle CPU time, median (range) | 0.33 ms (0.23–15.14) | 12.12 ms (0.89–13.17) |
| Helper idle CPU time, median (range) | 0.09 ms (0.00–1.17) | 0.46 ms (0.00–0.51) |
| Desktop median RSS / physical footprint | 114.4 / 39.2 MiB | 114.3 / 39.1 MiB |
| Helper median RSS / physical footprint | 22.3 / 8.2 MiB | 22.0 / 7.9 MiB |

The app and helper CPU ranges overlap, as do both startup ranges. The measurements are inconclusive for launch speed and short idle CPU changes. The first paired attempt stopped when the probe rejected startup timing in the 758 warmup. The table uses the complete rerun with the same benchmark and all three pairs. The helper exited after each completed run, and the fixture and saved files matched their fingerprints. This covers a short idle interval with one small scan. Sustained CPU, frame pacing and retained allocations remain open. [Raw samples](../../dist/native/Comparisons/757-758/startup-idle-resources.json).
