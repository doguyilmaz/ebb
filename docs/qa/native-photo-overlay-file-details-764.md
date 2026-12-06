# Distinguish both photos in Overlay

Build **0.8.517 /763** shows only filenames above Overlay. Two files named `Coast Final.png` look identical in those headers even when their folders and dates differ. The side-by-side cards can also start hidden thumbnail work while Overlay is reading the selected pair.

Build **0.8.518 /764** shows the name, distinguishing folder, logical size and modification date for both files in the same columns. Each **Location** action opens that file's exact recorded path. The divider reports how much of the frame shows the reference. The two identities occupy the same space while the images are loading and after they arrive.

The side-by-side cards stay mounted so closing Overlay can recover their inspection state. Hidden cards stop starting independent photo reads. The existing query still verifies both source files for the Overlay pair.

## Verification

- The same-name mounted fixture reproduced missing folder labels in light and dark on 763.
- On 764 the two folder labels align at 630 points in both appearances and keep their positions across the held load. The mounted native divider still clips and drags in place. A separate preview probe records zero catalog checks while an uncached card is hidden and one exact-path check after it is shown.
- In the locally signed app, **Duplicates → Similar images → Overlay** compared two owned `Coast Final.png` files. The reference and comparison sheets exposed the exact North and South paths with **Copy location**. The divider's accessibility Increment changed the reference share from 50% to 60%. Choosing the next candidate reset the share to 50%, and returning to side by side kept that candidate. Three fixture files passed identity and content checks after shutdown. The helper recorded zero operations and zero reviews, and created no global scan.
- Both native image and PDF integration tests passed with the packaged helper. They verify guarded previews, changed or retired sources and the PDF page comparison. The bundle passed strict, deep local signature verification.
- The full Swift run reported 1,192 XCTest cases, seven opt-in skips and zero failures. All 364 Swift Testing cases passed. The two packaged visual integration tests above ran separately with their owned helper fixtures.

[763 and 764 comparison](../../dist/native/Comparisons/763-764/overlay.html) · [Verification results](../../dist/native/Comparisons/763-764/verification.json).

The request probe only measures catalog checks. Physical presentation timing, system keyboard navigation and spoken VoiceOver remain open.
