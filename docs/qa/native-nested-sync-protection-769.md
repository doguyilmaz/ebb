# Recheck sync protection below the scanned root

An ordinary review can target a folder or file below a saved scan. In **0.8.522 /768**, the live macOS sync check covered the scan root and its ancestors. The saved tree carried sync boundaries observed at scan time. A directory becoming a sync root after the scan could leave a target below it reviewable even though the scan root itself was still local.

Build **0.8.523 /769** rechecks each runnable target's directory alongside the existing root check. A directory target is checked itself. A file or leaf shortcut is checked through its containing directory. Preparing and approving each review reuse a single observation per directory during that stage. Execution checks again before each item. A positive macOS sync observation uses the existing `scan-location-protected` response and identifies the directory in the message.

If syncing starts during a batch, completed items retain their receipts and the remaining items stay unprocessed. The app can still show explanations for already-protected rows. The affected scan remains available until a fresh scan updates the protection shown in Browse.

## Verification

- The read-only baseline reproduces review creation and approval after the test observer starts reporting a nested sync root. It creates zero file operations. The candidate refuses both requests and preserves the generated file.
- In the owned two-item test, a local file moves to the sandbox Trash before the second directory becomes synced. The batch stops with the first receipt, one unprocessed item and an unchanged saved scan. The protected payload remains intact and the completed receipt restores the first file. Replay is refused.
- A separate namespace check confirms that a leaf shortcut uses its containing directory and that a file under the reported sync root is refused. The root-wide protection and server conflict tests still pass.
- All 30 tested Go packages and eight focused race-detector cases passed. Both prepared packages passed strict, deep signature verification. The 769 helper passed all seven packaged checks for bound locations, replacement, duplicate detection and review.

The transition tests inject observations at the macOS metadata boundary. They cover a target and its ancestry. Discovery of an unmarked custom provider and new synced descendants inside an already-selected enclosing folder remain open.

## Local workload

Five alternating pairs of the signed helpers followed one warm-up pair. Each measured run used the same 55,032-file local fixture and reviewed 16 extra copies. All recorded trees matched and every removed copy was restored to its original contents.

Review preparation had a 3.2 ms median on 768 and 2.8 ms on 769. Moving all 16 reviewed files to Trash had a 20.2 ms median on 768 and 21.2 ms on 769. The ranges overlap at both stages. Approval runs between the timed stages. Remote-provider latency remains open.

[Stage timing chart](../../dist/native/Comparisons/768-769/benchmark.html) · [Raw observations and verification](../../dist/native/Comparisons/768-769/verification.json).
