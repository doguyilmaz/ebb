# See what happened to each reviewed Trash item

Build **0.8.320 / 566** reports the checked top-level Trash outcomes from the execution response and saved cleanup history. **View Trash results** opens the named items, protection reasons and the count of entries removed inside an incomplete folder. The native summary labels an operation as partial when it removed entries before it stopped. Its reviewed size remains available from history.

| Before | After | User impact |
| --- | --- | --- |
| The Trash folder showed a single aggregate result. | The helper records a named outcome only when it can verify what happened to that entry. | The operator can distinguish permanently deleted files, protected folders, incomplete folders and entries the operation did not process. |
| The history record only had a general message for incomplete emptying. | The receipt keeps the exact totals and places retained entries first if the detailed history record is too large. | The remaining reasons are visible and the detail view says when history shows a subset. |
| Completed operations notified every event listener with the receipt. | The completion event preserves its previous payload shape, and the execution response carries the new detail. | Large Trash receipts stay out of the event stream. Older records retain their prior presentation. |

The execution response contains all reviewed top-level results. Saved history keeps named details within a 128 KiB budget for large Trash records. A partial result reports individually completed removals inside the incomplete folder as a count. The result does not infer the status of files that were outside the review.

## Verification

- The mounted details panel passed in light and dark appearance. The rendered fixture shows all four outcomes, the protected branch's reason, one removal inside an incomplete folder, and history coverage of four out of eight items. The Swift decoder still reads earlier receipts without the new fields.
- The full Swift suite passed 978 XCTest and 307 Swift Testing cases, with seven optional XCTest cases skipped.
- On an owned APFS fixture, the signed 566 helper left both entries unprocessed when the reviewed contents changed. A fresh review then deleted one named file and retained one protected directory. The saved history page matched the execution response, and both reports matched the actual filesystem. The signed helper also passed bound-source replacement and recovery checks.
- A separate owned Trash with 5,001 entries produced all 5,001 named outcomes in the 1.38 MB execution response and retained the exact total with 473 named rows in history. The folder was empty after execution. In that single local run, review preparation took 64 ms and execution took 874 ms, including HTTP.
- The Go suite passed across 30 tested packages. Targeted tests under the race detector covered Trash outcomes, a 10,000-row receipt with a protection reason at the end, and the unchanged completion event payload. The native package passed strict signature verification and the recorded hashes for 565 still matched.
