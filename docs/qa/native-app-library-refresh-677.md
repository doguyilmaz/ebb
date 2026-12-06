# Refresh the app library without closing the open check

Build **0.8.431 / 677** gives the Library refresh button the same catalogue reader as automatic updates. The library status shows the read in progress. An unchanged result keeps the native app list, current file report, last check time and edited selection. A partial read keeps the previous library and reports the unavailable locations in its status. A changed catalogue uses the existing inspection freshness rules. An expired report stays readable and requires a new check before review.

The library reader accepts a result only for the same connection, page, library source and chosen paths. Manual activation and filesystem-driven reads take turns. Repeated clicks during a read do not start another request. The existing **Check again** action still reads the selected app and its related files.

## Verification

- All 66 focused XCTest and 19 Swift Testing cases passed. The held catalogue response preserves the active native report ID and selection while pending. Unchanged and partial responses retain the listing and report. A changed response expires the report and preserves the displayed rows. A held manual read also verifies that a queued filesystem refresh waits and a repeated click stays coalesced.
- Both staged foreground apps used the signed builds with separate sandboxed homes and an equivalent two-app, 969-file fixture. The app’s compiled executable matched the staged version outside the embedded signature. The helper matched byte for byte. On 676, explicitly refreshing an unchanged library changed the displayed last check from 06:38 to 06:39. On 677, the refresh after 06:41 kept the previous 06:40 check and four data selections. **Review app data** listed exactly Application Support, Caches, Logs and Preferences, confirmed the app would stay installed, and was discarded.
- A deliberate fixture version change from 1.2.3 to 1.2.4 reached the 677 library through filesystem observation. The same app and four earlier selections stayed visible with review disabled. **Check again** then showed all four cleared paths with the recorded metadata-change explanation. Before the deliberate change the 969 original hashes matched. Afterward only the owned bundle’s Info.plist and embedded executable signature differed. Both helpers reported no global scan.
- The exact 677 helper passed all 16 sandbox checks, including attributed data, protected files, app review, reset, Trash and restoration of the fixture bytes. The prepared 676 executable, helper and Info.plist still match their original hashes. Both prepared packages passed strict signature verification.

## Foreground resource samples

Each build was sampled once on an Apple M2 Pro running macOS 26.7.1. `proc_pid_rusage` sampled process counters before clicking Refresh, through the catalogue read, and after the UI settled. Each interval has 102 samples. The memory entries show initial, sampled peak and final values.

| Build and process | Sample window | CPU time added | RSS (MiB) | Physical footprint (MiB) | Disk bytes read | Disk bytes written |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 676 Desktop | 7.930 s | 32.15 ms | 118.08 / 120.16 / 119.09 | 56.28 / 56.88 / 56.78 | 0 | 0 |
| 676 Helper | 7.930 s | 1.02 ms | 21.47 / 27.00 / 25.78 | 11.06 / 11.36 / 11.36 | 487,424 | 0 |
| 677 Desktop | 7.966 s | 35.94 ms | 134.28 / 134.41 / 134.38 | 54.03 / 54.16 / 54.13 | 0 | 0 |
| 677 Helper | 7.966 s | 0.06 ms | 27.11 / 27.16 / 27.14 | 11.83 / 11.86 / 11.86 | 0 | 0 |

These samples include idle time and window observation. The separate processes started with different memory residency. Host load and filesystem cache state were uncontrolled. Large real catalogues, repeated CPU and I/O measurements, long-session memory and physical frame pacing remain open.

Both foreground apps and their helpers exited. The identity and open-file checks allowed removal of 1.64 GiB of temporary build and fixture files. Prepared builds 676 and 677 remain available for comparison.
