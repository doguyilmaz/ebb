# Local reads and saved scan access in build 606

Prepared package `0.8.360` / `606`. Tested on arm64 macOS 26.7.1. The desktop bundle and packaged helper pass `codesign --verify --deep --strict`. The app binary, helper and Info.plist in prepared build 605 retain their previous hashes.

On macOS, the scanner, guarded directory readers, inspection metadata reader and storage catalog now require the kernel to accept and report the process policy for disabling automatic download of dataless files. The legacy live small-file endpoint uses the existing guarded directory reader for old unbound scans as well as bound scans. A folder that cannot be read because it is missing or lacks local metadata reports `409 scan-location-unavailable`. The stored-only request still reads the saved result. Bound reads retain the existing check for a different folder at the selected path.

## Verification

- A forced policy refusal stops full and incremental unbound walks using the default and generic readers. Live directory, metadata inspection and storage-folder discovery also report the refusal before trying to open the fixture.
- Both signed helpers scanned the same layout in separate sandbox homes and returned the recorded big file and the live small file. After the fixture folder was moved, 605 returned HTTP 200 with the small list omitted. 606 returned `409 scan-location-unavailable`. The recorded file remained visible using the stored-only request in both builds. Both conserved the scan ID, the hashes and modification times of `last.json` and `last.tree`, and the hashes and modification times of the two source files.
- The packaged bound-scan smoke passed capture, rescan, the return of a missing folder, refusal of a replacement at the same path and successful scanning after explicit reselection. The fixture checked the original and replacement bytes throughout.
- All 30 Go packages with tests passed. `walk`, `app`, `server`, `storage` and `dupes` passed with the race detector.

## Local directory measurement

The signed helpers served `GET /children?small=1&limit=5000` against 4,200 thin files in one local APFS folder. Each response contained the same 4,200 names in descending size order. Each build ran twice in reversed order. Each run discarded three warm-ups and measured 20 requests from dispatch through JSON decoding.

| Build | Samples | Median | Range |
| --- | ---: | ---: | ---: |
| 605 | 40 | 12.56 ms | 10.60–19.01 ms |
| 606 | 40 | 7.95 ms | 7.10–11.30 ms |

The median was 37% lower for this fixture. This measures a warmed local directory endpoint, with full scans, provider performance and UI latency outside its scope. The packaged run exercises a kernel that accepted the policy. The refusal is simulated in the Go test. Live iCloud, Google Drive, Dropbox, Mega and other provider placeholders, sync behavior and disconnection remain open.
