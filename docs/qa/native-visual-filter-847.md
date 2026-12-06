# Keep the comparison while filtering visual results

In 846, typing **Beta-Web** while comparing **Alpha-Export** silently replaced the comparison preview with Beta-Web. The filter narrowed the list and also chose its first row. Build **0.8.601 / 847** keeps the existing reference and comparison in view while the list changes. When the comparison is outside the filter, no other row is marked selected. An empty filter result explains why the list is empty beside the retained previews.

**Show in results** clears the filter, restores the list if the comparison was enlarged, and scrolls to the exact compared file. The result list still accepts a new choice directly. PDF comparisons keep the current page. **Check exact copies** uses the file in the preview, including when that file is outside the filter. Exact-copy search keeps its existing verification of the selected file.

The layout tests cover 300 candidates in both appearances, a nine-result filter, an empty filter, and returning to the previously compared result far down the list. The mounted check verifies the unchanged list bounds and exact-copy request. A separate expanded PDF fixture keeps page 7 and the same compared document.

The focused Swift run passed 49 cases and skipped three opt-in helper integrations. All three passed separately against the exact helper bundled in 847. The photo and PDF checks mount the native workspace, validate guarded previews and confirm that the search creates no global scan. The catalog check ranks 599 candidates from 600 images across bounded Vision batches and checks owner retirement. The bundle passed strict deep signature verification.

In isolated foreground versions of 846 and 847 at 1380 × 900, **Beta-Web** reproduced the old substitution and left **Alpha-Export** on screen in 847. The 847 exact-copy sheet listed **Alpha-Export.png** as the selected comparison and **Reference.png** as the reference. After cancelling the sheet, **Show in results** cleared the filter and selected **Alpha-Export** in the table. All three fixture files retained identical SHA-256 values. Foreground PDF interaction, physical input, spoken VoiceOver and frame pacing were outside this check.

[Native captures](../../dist/native/Comparisons/846-847/comparison.html) · [Photo integration](../../dist/native/Comparisons/846-847/photo-probe.json) · [PDF integration](../../dist/native/Comparisons/846-847/pdf-probe.json) · [Catalog integration](../../dist/native/Comparisons/846-847/catalog-probe.json)
