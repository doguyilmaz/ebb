# Review the same local folder through macOS path aliases

Build **0.8.542 /788** could scan and display a local folder under a short macOS path such as `/tmp` or `/var`, then refuse a review of the whole folder. The folder walk resolved the parent before opening it. Its final metadata read used the displayed spelling with a no-follow open, which rejected the system's parent symlink.

Build **0.8.543 /789** uses the same resolved path for the walk and final metadata read. For an aliased parent, it also confirms that the alias still reaches that parent. The final device and inode check, strict opens, native provider metadata checks, and independent cleanup execution checks continue to apply. The review and receipts retain the spelling recorded in the scan.

## Packaged helper comparison

Four trials per spelling and build used generated nested folders and an unrelated neighboring file in disposable homes. Build 788 returned HTTP 409 for all four short-path reviews. Each refusal left the files intact and wrote no operation receipt. The four physical-path reviews succeeded.

The signed 789 helper accepted all eight reviews. Each trial checked one exact folder and one Trash receipt, with explicit approval before movement. Undo restored the original directory inode and every byte of the generated file. The neighboring file and scan location were preserved. Both application bundles passed strict deep local signature verification.

## Regression coverage

- The lower-level regression detects the false refusal on 788 code independently of the package. The final run of all 30 Go packages used the default macOS temporary path, including the app and HTTP tests that previously failed there. Focused race tests and `go vet ./...` passed.
- The metadata tests cover an unchanged parent alias, a changed parent, a replaced reviewed folder and a symlink at the selected leaf. The existing simulated synced descendant, online-only descendant and mount cases still reject the entire folder.
- The 789 helper also passed seven bound-scan, mixed review and duplicate checks, plus 17 app inspection and file-operation checks. The signed trials use local storage and the service API. They do not measure presentation timing or exercise a live cloud provider.

[Packaged trials](../../dist/native/Comparisons/788-789/review-paths.json) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/788-789>)
