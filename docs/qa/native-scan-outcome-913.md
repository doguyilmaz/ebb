# Knowing which scan finished

Build 0.8.667 (913) shows an unconfirmed full scan or change check in the existing location control when a submitted request returns idle with only the earlier snapshot. The details name the requested folder. Opening them after stopping a scan of a different folder also names the interrupted folder and labels the action for the saved location separately.

A running 913 helper reports its last cancellation to other connected clients and clients reconnecting to the same process. When the next scan succeeds or another process publishes a replacement scan, the workspace shows that result. A successful publication wins over a late Stop. The cancellation is process state. After restarting the helper, only the saved scan persists. Older helpers support the previous local Stop feedback and omit the new status field.

## Checks

78 focused native tests passed (21 XCTest and 57 Swift Testing). Tests exercised an unchanged old result, a newly published unchanged result, a successful retry, another client's cancellation, connection replacement and completion-event bursts. The native toolbar and its details were mounted in light and dark at their existing sizes with different attempted and saved folders. All 30 Go packages with tests passed. The API, app, server and daemon race suites passed. The Stop, external replacement and late-cancellation tests also passed eight repetitions with the race detector. A control using the previous cancellation check reported “the scan was stopped” when the test canceled during watcher handoff after publication.

Using the signed 913 helper on a temporary APFS folder, the first change check picked up fixture creation. A second check reported zero folders rechecked, published a distinct scan ID in 44 ms and preserved the file contents. A missing acknowledgement was injected separately in the native transport fixture. [Recorded change checks](../../dist/native/Comparisons/912-913/quick.json).

## Stop during a scan

The two packaged helpers alternated against the same 35,000 folders. After one warm-up per build, five measured stops per build kept the previous result and the file identities, modification times and digests of its two saved files. The subsequent complete scans found 35,000 files and 35,001 folders and produced identical tree fingerprints. All five 913 cancellations were visible in both scan and workspace status. Build 912 omitted the outcome. [Paired measurements](../../dist/native/Comparisons/912-913/stop.json).

| Measure | 912 | 913 |
| --- | ---: | ---: |
| Median Stop request to observed idle | 15.95 ms | 15.92 ms |
| Median helper CPU over Stop | 9.61 ms | 9.63 ms |
| Largest observed lifetime peak physical footprint across Stop samples | 33.34 MiB | 34.84 MiB |

The Stop timing includes polling. The footprint includes the helper's earlier work in the same process.

## Browse list on the same candidate

On a Mac14,9 running macOS 26.7.1, two fresh 913 processes each completed three Storage to Browse round trips after a warm-up. The generated directory contained 2,000 top-level entries. Each of the six synthetic wheel inputs advanced the list. All four returns recovered the previous offset exactly. All twelve page transitions reached the requested destination with unchanged window bounds. The original files and saved scan retained their fingerprints.

On the two first visits the click-to-first-observed-content-change intervals were 136.5 and 128.4 ms. The last observed changes occurred at 202.8 and 193.8 ms. The four return visits showed their first changes between 106.8 and 120.2 ms. Median desktop CPU time over three circuits was 984 ms with a median sampled physical footprint of 59.5 MiB. These are signed-app route measurements with synthetic input. First-entry latency, physical trackpad pacing and longer-session memory growth remain open. [Per-transition samples](../../dist/native/Comparisons/912-913/browse-scroll.json).
