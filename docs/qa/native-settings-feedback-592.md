# Settings feedback and visual checks

Build **0.8.346 / 592** gives the Settings footer enough room for both lines of its feedback. At the 720-point settings width, saving now shows “Waiting for the engine to confirm your changes.” A failed save shows “Your edits are still here. Review the save details.” The feedback wraps within the fixed footer, and the button positions stay fixed as the state changes. The full hint is also available in the tooltip.

The five visual tests identified in [591](native-connection-shutdown-591.md) passed alongside 13 related cases. Their checks now measure these specific behaviors.

- Duplicate comparison measures the same area before and after refresh. Crops of both captions from the earlier failing state contained identical pixels.
- The single-keeper review checks for two distinct painted text rows for the heading and the long kept path. The earlier OCR boxes overlapped even though the painted rows were separate.
- The Storage overview measures the painted Browse label across saved, loading, empty and failure states. A crop of the estimate isolates it from the map labels.
- Review search uses a distinctly named file. This removes the OCR ambiguity between zero and the letter O while preserving assertions on filtering, the full action count and footer placement.
- Settings checks the painted position of the feedback and verifies that the final word is visible in the narrow and wide layouts, across both appearances.

The prepared desktop and helper passed strict signature verification. The signed helper passed selected-folder capture, rescan, replacement refusal and explicit reselection. The earlier desktop, helper and Info.plist hashes matched their pre-build values.

The serial full run passed 1,008 XCTest cases with seven environment-dependent skips. All 317 Swift Testing cases passed. The five visual cases passed in this run as well.
