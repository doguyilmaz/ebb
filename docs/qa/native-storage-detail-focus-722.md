# Storage file details and AppKit focus

Build **0.8.476 /722** moves focus to the window before an active Largest items button is disabled or retired. When the file detail closes, the workspace still restores the initiating row or the expanded map. The row keeps its native disabled state while the detail is open.

## Reproduction and diagnosis

The existing mounted Storage file-detail test passed on 721 and emitted 58 AttributeGraph cycle diagnostics. LLDB stopped at `AG::Graph::print_cycle` on the main thread during detail presentation. `OverviewMapSurface.updateNSView` disabled the focused `OverviewMapItemButton`. AppKit's `NSCell.setEnabled` looked for the next key view, reached `NSHostingView.acceptsFirstResponder`, and read the SwiftUI responder graph while the original layout transaction was still open.

On 722 the native button relinquishes focus before that state change. Repeated values also skip the AppKit enabled setter. The mounted test now covers 1200 × 740 and 1380 × 900 point windows in both light and dark appearance. It checks the exact file path, focus release while covered, return to the same native row or chart, the map highlight and unchanged geometry. It issues zero separate folder-tree requests. The 27-test focused run passed with zero cycle diagnostics.

The full serial run also had zero cycle diagnostics. It ran 1,130 XCTest cases with seven environment-gated skips and zero failures, and passed all 355 Swift Testing cases.

## Compare 721 and 722

Open each build from the [local comparison catalog](native-comparison-catalog.md) on the same saved scan. Focus a file under **Storage → Largest items** and press Return. Focus moves to **Back to Storage**. Activate Back or press Escape to return to the exact row. Expand scanned folders, open the same file, and press Escape twice to return first to the expanded chart and then to the landing view.

The prepared 721 and 722 apps both passed that foreground sequence in separate signed sandbox copies, including the exact location. The first 722 attempt missed one synthetic Escape. The paired rerun verified the active PID before keyboard input and sent separate key-down and key-up events. Both passes preserved the generated files and the saved tree and metadata fingerprints, and recorded zero cleanup operations. Build 722 passed strict signature verification and six signed helper controls for selected locations and duplicates.

Display frame pacing and spoken VoiceOver remain open for this route. [Earlier Storage verification](native-storage-file-detail-680.md).
