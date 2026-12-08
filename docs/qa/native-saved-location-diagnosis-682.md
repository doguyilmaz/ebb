# Diagnose an unavailable saved location

Build **0.8.436 /682** asks the background service for a specific reason when it checks a saved location. An online-only folder offers manual download and another connection check. A mounted disk without a verifiable identity offers reconnection of the original disk or a new location. Scan details and Browse keep the saved scan available during recovery.

The verification request still carries the full original root identity. Only an exact match restores the live list. A known replacement needs fresh explicit selection. The recorded map, snapshot and draft stay in place. A blocked cleanup review clears its confirmation while retaining its recorded items.

## Baseline

Scanned an owned APFS disk image through the signed 681 helper using the dedicated bound-scan route. Detached the image and mounted an owned read-only ISO at the same path. The 681 app reopened the saved scan and displayed the generic **Scan location unavailable** reason in Scan details.

## Verification

- The signed 682 app reopened the same saved scan with **Disk identity unavailable** in the toolbar, Scan details and Browse List. The live list showed recovery guidance. The saved list still showed `Original archive.bin` with cleanup and Finder controls disabled. It showed none of the replacement volume's files.
- Reattaching the original APFS image triggered identity verification. **Try live list** became available and revealed the two original files, including the small file folded into the saved tree. The saved scan did not change.
- Prepared a cleanup review for the exact `Original archive.bin` path and checked the acknowledgment. Replacing the APFS image with the read-only ISO disabled the Trash action and cleared the acknowledgment. Restoring the original image left the same review visible and required a fresh acknowledgment. Discard returned to the same selected file. Both original files, the replacement file and both saved scan files matched their fingerprints. Both app sessions exited and the test disk image detached.
- 51 XCTest and 32 Swift Testing cases passed. The controlled responses check online-only and missing-identity reasons, matching and replacement identities, request scope and draft preservation. Both specific recovery messages fit the 360-point Scan details popover in light and dark appearances. The exact packaged helper passed five bound-scan smoke checks. Build 682 passed strict deep signature verification, and build 681's Info.plist, executable and helper hashes matched.

The real-volume replay verifies APFS and read-only ISO identity transitions. The online-only transition used a controlled response. Live cloud provider behavior, physical drives and network volumes remain outside this check.
