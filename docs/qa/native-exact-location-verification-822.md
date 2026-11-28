# Keep exact-copy results visible during disk verification

Build **0.8.576 / 822** shows **Checking scan location** above the previous exact-copy results while ebb verifies the disk that produced the saved scan. The comparison, selected keeper and recorded paths stay in place. Search, repeat, review and Finder actions wait for the disk check. The native copy rows and their context menus keep the recorded location available to copy. Exact searches in a separately chosen folder have their own source and remain available.

A matching identity restores the controls. A disconnect or a different disk at the same mount path leaves the result available for reference with the appropriate location diagnosis. The helper still independently checks the bound disk for each new search. The desktop check keeps the visible controls and already captured commands consistent with the active verification.

## Signed foreground walkthrough

Two locally signed builds each used a 192 MiB APFS image with two identical owned files and their original saved scan. After switching back from Finder, the replay held the helper before it could answer the identity check. In 821, Search, Review and Finder remained enabled. In 822, the Duplicates page reported the active check and disabled all three until the same identity was confirmed.

Both replays then detached the original image, remounted it and substituted a different APFS image at the same path. Build 822 kept its comparison visible, restored the controls for the original disk and reported the different disk as **Scan location changed**. Its window and result heading had identical Accessibility bounds across all stages. The saved scan and exact result remained identical, both owned file identities and fingerprints matched, and there were zero file operations.

The held-response regression rejects both a captured Search command and a direct request while verifying the saved disk. It verifies that a separate folder stays available and that the first valid Search after verification sends one request. Mounted SwiftUI coverage checks the status and retained heading, and native AppKit coverage checks the keeper and Finder controls, keyboard path and context menus in Compare and Groups. The seven packaged-helper checks cover bound scan, failure recovery, retained results and review boundaries. A separate native integration test uses the packaged helper for independent folder search, guarded PNG and PDF previews, keeper selection, Trash and Put Back. It creates no saved disk scan.

The full Swift suite recorded 1,249 XCTest cases with eight conditional skips and zero failures, and 377 passing Swift Testing cases.

The walkthrough uses macOS mount events on disk images and the Accessibility tree. Signed-in cloud providers, physical external media and display frame timing remain open.

[Walkthrough data](../../dist/native/Comparisons/821-822/walkthrough.json) · [Packaged-helper checks](../../dist/native/Comparisons/821-822/helper-checks.txt) · [Independent folder integration](../../dist/native/Comparisons/821-822/folder-store.json) · [Finder comparison](<../../dist/Compare Apps/05 Önce ve sonra/821-822>).
