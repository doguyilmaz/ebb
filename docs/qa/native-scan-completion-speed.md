# Scan completion and checks for changes

Prepared **0.8.186 /432** from `06f8e48`. It covers `d07ce14` through `06f8e48`.

- End-of-scan detectors read each DerivedData `info.plist` in process instead of starting `plutil` per folder. The simulator device and runtime queries run together with a 10 s timeout each.
- DerivedData is reported as orphaned only when its project is certainly gone. A permission error or an unmounted volume no longer counts as gone.
- The native app waits 50 ms for the events that end a scan to settle and then refreshes once.
- An interactive check for changes waits for a long FSEvents history replay to finish instead of falling back to a full walk after 1 s. Each fallback reason goes to the daemon log.
- The hosted page shows the connection screen at once after losing its session.

## Measurements

These figures come from the implementing changes. They were not measured again on the 432 package.

| Change | Fixture | Before → after |
| --- | --- | ---: |
| `detect.Run` median | Real home | 760 to 793 → 201 to 205 ms |
| Requests after a scan ends | `ScanCompletionEventStormTests`, four events through a mocked transport | 27 → 9 |
| Check for changes after 8,000 folders were created and deleted (64,187 events) | 46-folder temporary root on the data volume | 1.093 s full walk → 1.116 s incremental |
| Hosted page after losing its session | Hosted page | about 1 s blank → connection screen at once |

The test asserts 9 requests with one per endpoint. The count of 27 for the earlier client is not in the repository. The fixture root is tiny, so its full walk is as fast as the replay. On a full data volume the same fallback would walk the whole tree, which takes about 30 s.

## Validation

`make check` passed: go vet, all 30 Go packages with tests, gofmt, the UI typecheck, 81 bun tests and `swift test` (827 XCTest cases with 7 skipped, 253 Swift Testing tests). The app, fsevents, server, daemon and detect suites passed with the race detector. All 20 `make e2e` scenarios passed.

The package signature passed a strict deep check. The bundle reports 0.8.186 build 432 and its helper reports 0.8.186. The packaged helper passed bound scan and rescan with a home-relative finding and refused a replaced root without changing the saved result or either fixture tree. Its incremental age check matched a full scan across all three checked directories. All 790 fingerprints across 158 prior apps matched. Removing the build scratch released 333,082,624 allocated bytes.

## Open

A check for changes on a different volume still always reads the whole tree, pending a product decision. App launch time and frame pacing remain unmeasured.
