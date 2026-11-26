# Quick Actions pointer and keyboard focus, build 619

Quick Actions gives its Search button and task rows a focus outline during keyboard use. Opening with the pointer keeps the controls quiet and leaves AppKit's native initial focus available for Tab and VoiceOver. Reopening reads the new input method and keeps the previously selected task group.

The input observer accepts events from the popover's own window and its current owner. A native trace showed Tab addressed to the main window while the popover held the focused control. The owner is held weakly and released when the popover closes. Search still opens Spotlight from the close callback.

## Verification

- A live 1200-point dark fixture opened Quick Actions with the pointer in builds 618 and 619. The measured Search button bounds stayed the same. Outline-color pixel counts were 236 in the earlier pointer opening, zero in the revised pointer opening, 236 after Tab and Shift-Tab, and zero after reopening with the pointer.
- Two consecutive 33-step Argent replays select **Manage apps**, move through the native focus order, choose Search with Space and verify dismissal of Quick Actions. They type `cleanup` into the focused Spotlight field, verify the exact query and the Review cleanup result, and return with Escape. Reopening keeps Manage apps, and Escape closes the popover. The readiness check during Spotlight entry reported a small moving area near the focused input; the exact field value and result are hard checks in both runs.
- Two 14-step light appearance replays also pass. The light capture shows no outline pixels on pointer opening and 223 after Tab and Shift-Tab, at the same button bounds.
- All 22 focused Swift tests pass with visible AppKit placement enabled. The coordinator regression verifies that a keyboard reopening displays focus, a pointer reopening resets it, the hosted panel identity is retained, and closing drops the event owner. Layout checks cover all groups in light and dark. The real AppKit placement check covers two positions at the trailing edge of the current screen.
- Build 619 passes strict bundle signature verification. The executable, helper and metadata hashes for the 618 comparison bundle match their pre-test hashes.

## Coverage limits

The foreground run uses the production workspace and injected scan responses on macOS 26.7.1. This path reads and navigates a fixture and exercises no cleanup operation. Spoken VoiceOver, frame pacing, multiple displays and the macOS 12 runtime remain open.
