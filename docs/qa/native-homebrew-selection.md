# Homebrew inspector selection continuity

November 17, 2026. Follow-up to the [inspector presentation](native-homebrew-inspector.md). All seven parent workstreams remain open.

## Reproduced defect and change

Switching between two long package descriptions retained the previous package's detail scroll offset. The newly selected package could open below its name and installed/catalog versions. A mounted native `BrewView` regression reproduced an offset of **306 points** where the new package should start at zero.

The inspector's scroll surface now uses the selected package identity. A different package starts at the top; reading the same package's inventory again retains the same native scroll surface and reading position. The fixed action footer and outer inspector geometry stay in place. Package matching, reviews and execution policies are unchanged.

## Verification

- Before the fix, `BrewInspectorSelectionTests.testNewPackageStartsAtTopWhileSamePackageRefreshKeepsReadingPosition` failed on the new-package offset (306 instead of 0).
- After the fix, the same test passes, including actual overflow, same-package native scroll identity/position retention and unchanged inspector frame after selection.
- The full focused `--filter Brew` run passes: **49 XCTest functions and 26 Swift Testing functions, 75 total**, zero failures. This includes the existing version/detail render matrices, stable native-list geometry across phases, cancellation, review and management checks.
- Only injected package inventories and test operations were used. No real Homebrew command or user package mutation ran.

## Live acceptance remains open

The retained isolated 386 harness opened and its empty inventory screen was captured. The first accessibility click failed with LaunchServices `procNotFound`; a fresh path binding then timed out on the same action. A current screenshot still showed the initial state, and a coordinate fallback again returned `procNotFound`. No dependency disclosure, review or selection journey was accepted from these attempts. No Homebrew harness process remained in the subsequent process check.

This tool failure does not establish a production input defect. The native regression above is independently reproduced and verified, but does not replace foreground pointer/keyboard acceptance, physical frame pacing, VoiceOver, large/cask inventory journeys or actual Homebrew installation integration.

## Artifacts

Prepared comparison: **0.8.146 /392**, `dist/native-refined/Prepared/0.8.146-392/ebb Refined.app`. Release build and strict deep signature verification passed. The existing duplicate `-lobjc` linker warning remains. All **590 prior comparison artifact hashes** are unchanged. Packaging and preservation results are recorded in [the artifact record](native-homebrew-selection.json). Earlier comparison apps remain the visual history; the existing live QA harness is not a shipping build.
