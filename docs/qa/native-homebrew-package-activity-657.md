# Keep Homebrew progress on its package

| Before | After | Why |
| --- | --- | --- |
| The operation strip identified the reviewed package. Its row and version card still advertised an available update. | The status line and version card use the reviewed package's current phase or outcome in Homebrew and Homebrew apps. | The operation remains visible even while the user inspects another package. |
| The version card described the earlier version as installed while the command or final read was still running. | During those phases, the label names the last successful read. A completed check restores the installed-version label. | The user can distinguish the last observation from the result being verified. |
| A single installation's path was visible only through its info popover once inventory had loaded. | The inventory footer shows the selected installation path. | The exact location is available while reading package details. |

The native list updates the existing target cell and its accessibility label as the operation changes phase. The list retains its viewport and cell instances during phase-only updates. The initial review and the verified package outcome use the same exact package identifier. [Active package in dark appearance](images/homebrew-updating-657-dark.png). [Browsing a different package in light appearance](images/homebrew-updating-browse-657-light.png).

## Verification

- Mounted Homebrew checks cover 900 and 1112 points, both appearances, long package names, phase changes, a failed final read and successful verification. They assert target and neighbor cell identity, exact status, scroll position and readable operation controls while inspecting another row. The focused run passed 54 XCTest and 49 Swift Testing cases.
- The final [native replay](../../macos/InteractionFixtures/Homebrew/qa-homebrew-version-result.yaml) passed twice, with 54 actions and checks per pass and no warnings. It checks setup on the exact row, continued progress when browsing another package, the earlier installed version, unchanged and verified outcomes, and the exact installation executable. The fixture holds phases in memory. The results cover the injected Homebrew path.
- The shared fixture builder successfully linked and signed both Homebrew and Duplicates after the production entry point moved. The Homebrew replay also corrected older accessibility role selectors and waits for the phase or review evidence when intentional motion is present.
- Prepared 657 passed strict deep signature verification and all five packaged bound-scan checks. Prepared 655 passed signature verification after comparison.
- The full suite passed 1,072 XCTest and 327 Swift Testing cases, with seven optional XCTest skips.

Real package changes, foreground frame pacing and sustained resource measurements remain open.
