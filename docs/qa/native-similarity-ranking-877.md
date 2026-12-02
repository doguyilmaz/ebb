# Finding another version of a photo or PDF

In build 876, filtering 2,000 images down to the file at position 100 gave it the number 1. Build **0.8.631 (877)** keeps its original similarity rank. The arrow controls count the visible results. Clearing the filter restores the complete list and its selection. The native table reuses the catalog’s path index when all rows are visible.

PDFs with equal page counts are ranked by the largest visual difference between corresponding pages. When those differences are equal, the sum across all pages now decides the order. File path settles a remaining tie. In the regression, the reference has pages A and B. Both A/A and B/A have the same worst difference, but only A/A has an unchanged page. Build 876 put B/A first because of its filename. [Baseline failures](../../dist/native/Comparisons/876-877/baseline.json)

## Photographic comparison

On macOS 14 and later, the Vision revision 2 analysis uses an ImageIO thumbnail with a 224-pixel longest side. Inspection still opens a separate preview at the requested resolution. The revision 1 route on older systems uses its existing input size. Rankings support visual review. Exact-copy search independently verifies file content before any Trash review.

The test used system-supplied macOS account pictures. Each reference had ten candidates, including its JPEG at quality 45, a 160-pixel version, a center crop and seven distinct images. The first set used four birds and four flowers at 512 × 512. The second used eight different subjects in portrait and landscape crops of 360 × 480 and 480 × 360. That second set was reserved until after the analysis size was chosen. The same candidates went through the old and new optimized analyzers.

| Copies among the first three results | 876 | 877 |
| --- | ---: | ---: |
| Birds and flowers | 18 / 24 | 24 / 24 |
| Instruments and nature | 22 / 24 | 24 / 24 |

The earlier analyzer sometimes ranked a different bird or flower ahead of a resized copy. All JPEG variants in both sets were already in the first three with 876. The gains were in resized and cropped files. These results cover 16 sources on one Mac with Vision revision 2. They do not establish a threshold for identifying duplicates, or accuracy on text-heavy screenshots, near-identical exposures, or a personal photo library. No source assets are distributed with the evidence. [First set, 876](../../dist/native/Comparisons/876-877/photos-old.json) · [877](../../dist/native/Comparisons/876-877/photos-new.json) · [Second set, 876](../../dist/native/Comparisons/876-877/holdout-old.json) · [877](../../dist/native/Comparisons/876-877/holdout-new.json)

### A small text change

A separate close-lookalike check put a small “Version 1” or “Version 2” caption on the same scene. In all eight searches, both builds placed the image with the different numeral first, ahead of the re-encoded copy with the original numeral. This is a concrete limit when reviewing exports, captions or screenshots. The visual workspace offers a separate **Check exact copies** action for that decision. [Earlier ranks](../../dist/native/Comparisons/876-877/labels-old.json) · [Current ranks](../../dist/native/Comparisons/876-877/labels-new.json)

## Resource use

Each optimized probe ran eight references and 80 candidate comparisons per process. Five fresh processes per build and set ran in alternating build order. Each trial verified that the full ranked output matched the earlier run. Medians include process launch, file decoding, Vision and writing the scores. Compilation was running on the machine during sampling.

| Median per process | Birds and flowers, 876 → 877 | Instruments and nature, 876 → 877 |
| --- | ---: | ---: |
| Peak resident memory | 64.0 → 42.7 MiB | 54.9 → 42.1 MiB |
| User + system CPU | 0.62 → 0.67 s | 0.51 → 0.56 s |
| Elapsed time | 1.31 → 1.28 s | 1.15 → 1.18 s |

Peak resident memory fell in both sets. Median elapsed time moved in opposite directions and CPU time rose by 0.05 s in each set. These samples measure the analyzer process. They do not measure foreground frame pacing or whole-app memory use. [Individual trials](../../dist/native/Comparisons/876-877/trials.json) · [Probe source](../../dist/native/Comparisons/876-877/corpus.swift)

## Verification

In a mounted 2,000-image workspace, filtering to the 100th image leaves one native row with similarity rank 100. Selecting it displays “Result 1 of 1” and keeps the preview tied to the same file. A long folder name previously extended 14 points past the selected row’s background. The check now measures every label against the actual AppKit row. A second check verifies the full short PDF name at a 186-point cell width. [Filtered workspace](../../dist/native/Comparisons/876-877/filtered-rank.png)

The focused Swift run executed 83 XCTest cases. Three fixture-dependent cases were skipped in that run and passed separately against the packaged helper. Fourteen additional overlay, exact-copy handoff and review layout tests passed. The signed-helper exercises ranked 599 candidate images across batches and 36 PDFs with four explicit skips. They checked source bytes, rejected changed files and retired previews, and confirmed that visual searches created no global scan. Twenty-four consecutive same-page PDF candidate changes reused the reference image each time. The mounted checks render native views. Live pointer interaction and older macOS runtime testing remain open. [Photo checks](../../dist/native/Comparisons/876-877/photo.json) · [PDF checks](../../dist/native/Comparisons/876-877/pdf.json) · [Catalog checks](../../dist/native/Comparisons/876-877/catalog.json)

To compare locally, open **Duplicates → Similar PDFs**, choose the [three sample PDFs](<../../dist/native/Comparisons/876-877/PDF samples>) as the folder and select **Reference.pdf**. In 876, **A - Both pages changed** appears first. In 877, **Z - One page changed** appears first. [PDF workspace](../../dist/native/Comparisons/876-877/pdf.png)
