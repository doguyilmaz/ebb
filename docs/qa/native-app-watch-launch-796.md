# Start a fresh Left behind watch on launch

Build **0.8.550 /796** lets the user choose **Watch this session** or **Watch on every launch** from Apps → Left behind. Each remembered launch builds a fresh baseline once a compatible helper is ready. The app saves the on/off preference in macOS preferences. Watch records, checked locations and review selections belong to the running session. **Stop & forget** clears the current watch and removes the launch preference.

## Verification

- Live signed 795 and 796 captures use the same fixture, dark appearance and 1380 × 900 window. Both choices also fit the 569-point mounted view in light and dark appearances. The 796 test run passed 38 focused XCTest cases.
- On signed 796, the remembered choice starts watching again after quit and relaunch. Moving the owned fixture app out of its Applications folder while viewing Storage adds one Left behind entry. The preference file matches its original SHA-256, and the fixture still has no disk scan. The watch stops on request, the session-only choice then works, and a subsequent launch offers both choices again. Every isolated GUI run exits with its helper.
- The packaged-helper integration test holds initial foreground work, resumes observation, catches the owned app move through FSEvents and verifies the exact data-only review, approved Trash and byte-for-byte Undo. It verifies a fresh session ID and empty candidates in a new store and HTTP 410 for both retired IDs. It also verifies that the separate service plist is kept.

[Before and after screens](../../dist/native/Comparisons/795-796/watch.html) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/795-796>)

## Idle sample

One warm-cache run compares two 10-second samples on the same signed 796 desktop and helper processes. Each sample follows three seconds of settling on the Storage page with an empty scan. Memory is the median physical footprint from 11 operating-system samples. The watch-on interval starts after the fixture baseline with the checked app still present.

| Watch state | Desktop CPU time | Helper CPU time | Desktop footprint | Helper footprint |
| --- | ---: | ---: | ---: | ---: |
| Off | 2.43 ms | 0.39 ms | 53.03 MiB | 9.17 MiB |
| On | 2.06 ms | 0.39 ms | 53.22 MiB | 9.24 MiB |

Both intervals recorded zero physical disk reads and writes for both processes. This spot check covers quiet time on a small fixture. Baseline time under large inventories, long-running leak checks, observation history across restart, closed-app monitoring and notifications remain open.
