# Keep scan-location filters quiet on pointer opening

| Before | After | Why |
| --- | --- | --- |
| The selected scope opened with AppKit’s blue focus ring. | The chooser uses ebb’s shared filter. Its selected segment has a quiet tint when the sheet opens by pointer. | Selection and keyboard focus are visible as different states. |
| The native filter and the location rows used different pointer and focus styles. | The same ebb outline identifies the focused filter or row during keyboard input. | The current control stays identifiable as focus moves through the sheet. |
| Filter changes cleared a hidden location through a SwiftUI change observer. | The chooser state retires the hidden location and its prepared scan synchronously when the scope changes. | The old confirmation cannot be used after the location leaves the view. |

The mounted test uses a real chooser state and a fixture service. It prepares an exact disk selection, applies the Cloud folders filter, rejects the old scan attempt, and checks the visible rows, sheet size and footer positions in both appearances.

The locally signed 845 and 846 packages were re-signed under separate QA identities with isolated homes. Both native sheets measured 740 × 548 pt. The same 320 × 39 pixel rectangle around the filter contained 996 blue focus pixels on 845 and zero on 846 before keyboard input. The sRGB count uses blue above green by at least 0.07, blue above red by at least 0.20, and green at least 0.23.

On 846 two Right presses focused Disks and then Cloud folders. Tab showed the thin focus outline on the cloud-folder row, and Space prepared that folder. Selecting Disks removed the folder and disabled Scan location. Return kept the sheet open. Escape returned to the unscanned fixture. The accessibility tree exposed the selected filter and the focused row. Spoken VoiceOver and an older macOS host remain separate checks.

All 85 focused XCTest cases and three Swift Testing cases passed. A final rerun of the scope regression verified two initial selection requests and no request for either retired attempt. Strict deep signature verification and the seven packaged-helper checks passed for **0.8.600 / 846**.

[Live comparison and measured captures](../../dist/native/Comparisons/845-846/comparison.html) · [Packaged-helper checks](../../dist/native/Comparisons/845-846/helper.txt)
