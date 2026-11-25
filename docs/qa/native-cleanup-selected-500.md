# See the checked cleanup items

November 25, 2026. Prepared build **0.8.254 /500**.

| Before | After | Why |
| --- | --- | --- |
| Clean up counted items outside the active filter. Seeing all checked items required changing the search and filters. | Show selected opens a flat list of every reviewable checked item across filters. | The list and Review selected use the same eligible set. Each item shows its action, and its inspector still offers the full locations. |
| Changing filters to find a hidden selection displaced the previous view. | Back to filters restores the previous search, kind, safety and ignored settings. The native list restores its scroll position. | A user can check the planned set and return to the same place in the cleanup list. |
| The general findings summary includes guidance and ignored items. | The selected summary shows the proposed actions for the checked set and calls out permanent deletion when present. | The summary describes the review the user is about to open. |

The selected view retains the existing checkbox mutations, individual inspection and review sheet. A new scan closes the selected view and clears the old checked set. A review or context-menu action still requires a current findings result. While the selected view is open, the action scope also tracks changes to the checked set.

## Verification

- The focused suite passed 23 XCTest and 29 Swift Testing cases. It checks the exact eligible set, preserves the four filters, retires an old selection scope after unchecking, and restores the scroll position in the virtualized 10,000-item native outline. The selected list and review action fit the 1112 × 704 workspace in both appearances.
- The complete Swift package finished without failures. XCTest reported 918 cases with seven opt-in skips. Swift Testing passed 284 cases.
- In the isolated 499 run, the Installers search hid one of two checked findings. In the final signed 500 run, Show selected exposed both checked rows with the complete action names. Back to filters restored the Installers query and the hidden count. The panel’s Review selected button prepared the same two-item plan from both views after receiving the displayed scope explicitly.
- Both local panel reviews contained exactly `Downloads/Setup-2.3.dmg` for Trash and `Library/Caches/com.example.editor` for permanent deletion under the demo home. Both previews were discarded before approval. The filtered list and both checks returned. All 60 recorded input hashes matched across the three demo runs. The helpers closed with no recorded operations or pending reviews.
- The final bundle’s helper matches the binary that passed native integration. The prepared 499 bundle retained its recorded hashes. The isolated final desktop executable matches the prepared executable after excluding its signature and signature-related link-edit allocation.

Live verification used the dark main workspace with a local demo scan. VoiceOver speech and physical frame pacing remain open.
