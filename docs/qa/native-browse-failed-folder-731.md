# Browse keeps the current list when another folder fails to open

Build **0.8.485 /731** leaves the current folder and the native file table visible while a different folder fails to open. The toolbar names the failed folder and offers **Stay here** and **Retry**. The search and file actions pause until a verified list is active. Live List also offers **View saved list** in its footer.

**Stay here** restores the previous table from a response scoped to the same connection, saved scan, revision and file view. A matching query needs no extra file read. **Retry** requests the failed file list again. A reported scan-location change keeps its own recovery options and retires the prior directory response.

## Comparison

The fixture opens `/scan` and then asks for `Archive Studio`. The next map succeeds, while the requested live, recorded or large-file list fails. The before and after captures use the same 1050 × 680 point mounted workspace. The normal window minimum is 1200 × 740 points. [Open the three comparisons](../../dist/native/Comparisons/730-731/browse.html).

The regression produced 15 failures against the 730 source with the earlier expectation that the full folder error be drawn in the compact toolbar. This included a hidden table in all three file views and the absence of an immediately reusable live or recorded directory response. At compact widths the 731 toolbar preserves the error prefix and truncates the folder name as needed. The full name is in the accessibility label and tooltip.

The mounted checks cover the table's identity, visibility, input state and frame, the on-screen recovery controls, and preservation of the cleanup draft. The return path uses exactly the original and failed file requests. Separate tests exercise a failed map and failed file read together, a successful retry and disabled keyboard selection on earlier rows.

The final native selection passed **68 XCTest cases**. The prepared app passed strict local signature verification and its packaged helper passed six bound location, scan, replacement and duplicate checks. Build 730 and the three screenshot pairs are available through the [comparison catalog](native-comparison-catalog.md).

The console was locked and the main display was asleep during verification. The hosted layout and request checks leave foreground pointer and VoiceOver interaction, display timing and sustained CPU and memory open.
