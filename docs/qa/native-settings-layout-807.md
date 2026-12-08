# Settings layout and save scope

November 28, 2026. Signed builds **0.8.560 / 806** and **0.8.561 / 807**.

General identifies which controls apply immediately and which need Save. The System, Light and Dark previews use the same miniature ebb workspace, including its navigation rail and disk ring. Menu bar access and the link to Connections share the same row layout. The Settings footer names the engine preferences it can save.

Scanning keeps the default location together and aligns the labels, descriptions and native controls across What stands out and Scan behavior. Old files uses a dedicated AppKit number field. Its unit clears the field surface at both tested widths, and input validation preserves the field and footer positions. The paired General and Scanning panels have matching sizes, and their headings fit on one line in the narrow layout.

Settings reopens on the last viewed category within the current app session. This follows the macOS convention of restoring the most recently viewed settings pane. [Apple Settings guidance](https://developer.apple.com/design/human-interface-guidelines/settings)

## Verification

The mounted suite rendered all four categories in light and dark at content widths of 720 and 1112 points. It checked painted panel bounds, corresponding Scanning rows, long Unicode locations, inline errors, save and retry states, and visibility of the rule list. The default panes fit the tested viewports. Thirty-two XCTest and nine Swift Testing cases passed. [Swift results and geometry](../../dist/native/Comparisons/806-807/swift-verification.txt) · [Narrow Scanning with validation](../../dist/native/Comparisons/806-807/preferences-validation-scanning-720-dark.png)

Foreground captures cover all four categories in both appearances and at 1200 × 792 and 1380 × 900-point window sizes. Build 807 retained the frame through those selections and returned to Connections after leaving Settings in all four sessions. In the dark 1200-point fixture, the native switch changed the draft, the review showed the intended setting, and the helper's saved data stayed identical until Save. Save changed only the background-scan flag, and a second save restored the original settings exactly. VoiceOver speech and physical transition pacing remain open. [Signed comparison](../../dist/native/Comparisons/806-807/comparison.html) · [Native check record](../../dist/native/Comparisons/806-807/native-setup-checks.json)
