# Keep visual comparisons after ejecting their disk

Build **0.8.553 /799** applies macOS disk-removal events to Similar images and Similar PDFs. The two modes keep their recorded matches and already mounted previews. Affected search work stops, and the detached comparison disables fresh preview reads, Finder actions and the exact-copy handoff. Its recorded locations remain readable. A remount at the same path requires a fresh folder and reference choice for each mode.

The comparison owner rejects a late result after cancellation. Ejecting the disk of an earlier comparison invalidates that comparison's file actions even when work on another disk continues. The preserved UI remains tied to the original result. Cached thumbnails can stay visible in their existing comparison.

## Verification

- Forty-six focused XCTest cases passed. The two opt-in photo and PDF integration cases ran separately against the 798 packaged helper. The 799 change uses the existing helper protocol. Regressions cover prefix lookalikes, same-path remount, a cancelled held comparison, a new search on an unrelated volume, and a retained result after cancellation.
- The signed 799 app used two photos and two PDFs on an owned APFS disk image. Both comparisons loaded real files. Ejecting the image kept the previous rows and disabled the native Finder and exact-copy controls in both modes. Remounting left both earlier selections disabled. Re-selecting the original folder and reference produced a new photo comparison and left the PDF selection pending. Re-selecting for PDFs restored that mode separately.
- The four original files matched SHA-256 after the remount and again after both comparisons completed. The isolated app and its helper exited, and the APFS image was ejected. The fixture home had no global scan.

Provider outages with a still-mounted namespace and live tests on physical devices remain open.

[Connected and ejected screens](../../dist/native/Comparisons/798-799/visual-disk.html) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/798-799>)
