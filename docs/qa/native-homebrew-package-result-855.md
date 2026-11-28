# Keep Homebrew progress and results attached to their packages

Build **0.8.609 / 855** names the target installation next to the active Homebrew steps. The package list and its reading position stay in place while the operation checks setup, applies the change and verifies installed versions. The status strip still identifies the package when another package is open.

Package details keep that package’s most recent result in their action footer. Opening it shows the captured outcome, installation and time. **Read again** updates the current versions while leaving the earlier result available. Finishing work on another package leaves each package’s result under its own identity. The workspace footer still links to the latest result when its package is elsewhere and uses the inspector’s link when that package is open.

The app keeps up to 32 package results per standard installation in the current session. The two installation prefixes own separate results even for the same token. The existing last app result remains available in Apps → Updates.

## Verification

- The focused run passed 8 XCTest and 38 Swift Testing cases. The mounted workspace checks cover light and dark at 900 and 1,112 points, long package names, selection during an operation and stable list bounds. The package history check records a confirmed result and an unchanged result for two formulae, reads again, then checks that the Intel installation has independent results.
- The [native replay](../../macos/InteractionFixtures/Homebrew/qa-homebrew-version-result.yaml) passed 58 checks and actions twice. It uses the shipping SwiftUI/AppKit components with in-memory commands and checks an unchanged outcome, progress while another package is open, the Apple Silicon prefix, a confirmed 1.0.0 → 2.0.0 update, and the original result popover after a later inventory read.
- The prepared 855 bundle passed strict signature verification. All seven packaged helper checks passed against an isolated fixture, including bound scanning, duplicate review and exact review discard. Swift release compilation took 133 seconds. The final selected XCTest and Swift Testing runs took 15 and 12 seconds respectively.

Real package commands, custom Homebrew prefixes and startup or frame pacing measurements are outside this run.

[Progress in light appearance](../../dist/native/Comparisons/854-855/brew-progress-1-light-900.png) · [Progress in dark appearance](../../dist/native/Comparisons/854-855/brew-progress-1-dark-900.png)

[Result after Read again in light appearance](../../dist/native/Comparisons/854-855/brew-package-result-after-read-light.png) · [Result after Read again in dark appearance](../../dist/native/Comparisons/854-855/brew-package-result-after-read-dark.png)
