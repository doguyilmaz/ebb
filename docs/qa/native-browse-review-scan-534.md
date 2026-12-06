# Keep Browse file reviews tied to their scan

Build **0.8.288 /534** sends the displayed scan ID with files selected in Browse. The helper checks this ID against the snapshot used to prepare the review and again before registering it if another scan has already published. If a new scan is available, ebb refreshes Browse and asks the user to select the files again. A response arriving after the app has already switched scans is discarded.

The desktop app checks that the connected helper supports the scan check before submitting a Browse selection. Older clients can still send explicit paths without a scan ID.

## Verification

- Both prepared helpers scanned the same folder on an owned mounted APFS image twice. The folder and its filesystem identity stayed the same across scans. The second scan recorded updated content at the same file path. Build 533 opened a review from the first scan's selection. Build 534 answered HTTP 409 and left the review queue empty. A request for the current scan and a legacy request each produced one unblocked Trash item for the exact selected file.
- Review preparation and discard left both fixture files unchanged and the operation ledger empty. In this single-file loopback fixture, the median of 30 current-plan requests was 0.836 ms in build 533 and 0.728 ms in build 534. The sequential comparison only checks for noticeable overhead in this case.
- Native transport regressions cover stale-response refresh and selection reset, retirement of a held plan after a scan change, and an older helper that does not advertise the feature. The full Go suite, race checks for app/server/clean, Go vet, web type checking and 91 web tests passed.
- The standard Swift run passed 1,247 tests and skipped seven opt-in cases. All seven then passed in separate runs with the prepared helper, a signed architecture fixture and a visible Quick Actions popover. The opt-in runs cover folder duplicates, the image catalogue, photo and PDF comparison, removed apps, architecture reads and popover placement at the display edge.
- The ad-hoc signed app passed strict signature verification. The previous app's executable, helper and Info.plist hashes matched. The packaged helper passed bound-scan recovery and the full native integration smoke, including file reviews, Trash and Undo, partial-operation receipts and app-data-only cleanup in an isolated home.

This covers scan changes at the same path on mounted APFS and the native client's response handling. Mounted cloud providers, physical media disconnection and rendered recovery feedback remain separate checks.
