# Make Homebrew’s execution phases visible

| Before | After |
| --- | --- |
| The operation title and explanation changed at each execution boundary. | The status area also shows **Check setup**, **Run command**, and **Verify result**. The active stage and completed boundaries have distinct symbols. |
| The operation title, package link and Stop control shared the status area. | The same area keeps the package link and Stop control beside the stages. The execution result appears there when the stages finish. |

The stage display follows the existing validation, command and installed-inventory callbacks. During cancellation it holds the last reported stage and exposes the stop state through its accessibility value. The result still reports the observed installed inventory. Plain inventory reads and package review preparation use their existing status.

The 62-point status area keeps the stage track and Stop aligned while the package link appears. Short visual captions fit beside the link at the 900-point workspace width. Tooltips and accessibility labels retain the full status detail.

The mounted 900- and 1112-point light and dark runs hold each execution stage, verify the visible title and caption, switch packages, then exercise a failed read of the result. The rendered stage and Stop region stays pixel-identical when the package link appears. The list keeps its frame and the same AppKit table throughout. A separate mount verifies that a result remains available from other pages until it is opened. The focused runs passed 54 XCTest cases and 39 Swift Testing cases. The Homebrew service cases use controlled commands and fixtures.

The macOS [Homebrew replay](../../macos/InteractionFixtures/Homebrew/qa-homebrew-version-result.yaml) ran twice using the linked native fixture, with 52 actions and checks passing each time. It checks review and version feedback, switching packages during an update, returning to the updated package and the exact installation path. The first replay found a stale path assertion left over from before the fixture gained two installation choices. The updated assertion matches the fixture’s exact Apple Silicon executable in the live popover. Argent recorded localized motion during some idle checks. The subsequent checks for package identity, active operation and verified result all passed. The fixture does not run the installed Homebrew executable.

The full serial Swift run recorded 1,025 XCTest cases with seven environment-dependent skips and zero failures. All 317 Swift Testing cases passed.

The prepared 599 desktop and bundled helper passed strict signature checks. The signed helper passed selected-folder capture, scan and rescan, replacement refusal with unchanged fixture trees, and explicit fresh selection. Build 598’s desktop, helper and Info.plist hashes match their pre-build values.

After the fixture exited, this run’s build products, temporary fixture and renders were deleted. They occupied 1,901,514,752 allocated bytes. The prepared app and existing comparison builds remain available.
