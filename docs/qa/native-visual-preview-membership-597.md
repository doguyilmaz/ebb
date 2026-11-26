# Look up verified visual preview sources directly

Build **0.8.351 /597** prepares a path-to-row index as part of each visual comparison result. This moves lookup preparation into the existing catalog actor. During preview admission, the desktop client can find the ranked candidate without scanning the rank list. It still compares the complete recorded request, including size, modification time, result time and file stamp. Page bounds, job ownership, cancellation and the helper checks before and after decoding remain in the read path.

## Measurement

The in-process debug test uses 19,998 ranked candidates, one reference and one catalog skip. Each batch checks 140 late, missing or altered requests with both the previous linear predicate and the current index. Both produce the same admission count. The test excludes index construction, file reads, decoding and drawing.

| Sample | Linear batch | Indexed batch |
| --- | ---: | ---: |
| 1 | 733.744 ms | 171.666 µs |
| 2 | 985.125 ms | 348.250 µs |
| 3 | 1,273.283 ms | 172.708 µs |
| 4 | 1,253.716 ms | 170.250 µs |
| 5 | 1,416.938 ms | 177.375 µs |

The median indexed batch took 1.23 µs per request. These samples were taken on the development Mac while release compilation was also running. Actual preview latency still includes guarded file reads and decoding.

## Verification

- 72 targeted XCTest cases passed in the standard run. The three opt-in cases passed separately with the exact bundled 597 helper, covering catalog paging, the mounted Similar images and Similar PDFs workspaces, guarded previews and catalog retirement.
- The desktop regression checked that altered file stamps and out-of-range image pages are rejected before a catalog request. The exact ranked file at inspection resolution reached the catalog check. The existing cancellation tests continued to verify that old reads drain before retirement.
- All 317 Swift Testing cases passed. Build 597 passed strict recursive signature verification and the bound-scan smoke test. Build 596’s executable, bundled helper and Info.plist matched their recorded hashes.
