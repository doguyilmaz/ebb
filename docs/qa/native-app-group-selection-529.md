# App file group selection

Build **0.8.283 /529** uses the same eligibility rules for each Apps file group and its corresponding data-selection shortcut. A mixed group shows how many eligible locations require an individual choice. An individually selected location stays checked when the group is cleared. Browser connections and other groups that require an individual choice have file checkboxes. Shared and unverified locations retain their reason for staying in place.

The **Selected** filter shows the exact draft. There, clearing a visible group clears its visible checked files, including individually chosen locations. The action can only clear items in that filter. The file inspector describes a measured, eligible file as **Available for review**. Review preparation and execution retain their existing engine checks.

## Regression

The new native regression produced nine assertion failures on the prior implementation. It covers a normal container mixed with a UUID-named metadata match, a separate browser registration, a filter narrowed to one exceptional path, a group menu and clearing the visible selection. An isolated copy of the earlier helper independently confirmed that the routine, UUID and browser locations were measured and the declared shared container was kept.

## Verification

| Action on the isolated Apps library | Recorded result |
| --- | --- |
| Clear and reselect **Containers** | The footer changed from two selected to one and back to two. The UUID row stayed unchecked and the group displayed **Choose 1 individually**. |
| Open the routine removal review | The native review showed the routine container. The helper recorded exactly the bundle and the routine container, with the latter identified by its bundle identifier. |
| Choose the UUID row, then clear **Containers** | The footer changed from two selected to three and back to two. The next review showed the UUID row and excluded the routine container. The helper recorded exactly the bundle and the metadata-matched container. |
| Discard both reviews and restore the draft | All seven fixture files retained their SHA-256 hashes. The helper had zero reviews, zero operations and no full scan. |

- The recorded macOS selection/review journey `qa-app-group-scope-529` passed two consecutive Argent replays with 39 checks and actions each. It started from an isolated, complete single-app catalogue using the release Swift objects and the identical packaged helper. One transition in the first run reported a small pixel change while the review settled. The following check confirmed the exact review row. The second run had no settlement warning.
- The file evidence popover visibly showed **Available for review**. It also showed a focus ring around **Copy location** immediately after a pointer open. The automation tree did not expose the popover's inner text, so the popover is outside the recorded replay. Foreground focus and VoiceOver verification remain open.
- 69 focused Swift tests passed. The full native suite passed 1,242 tests with seven fixture-dependent skips. The signed packaged helper separately passed the owned inspection, review, reset, Trash and Undo smoke suite.
- Build 529 passed strict deep signature verification. The previous build's app executable, helper and Info.plist retained their SHA-256 hashes. This checkpoint verifies file selection and review scope. It does not measure library-scale response times or establish reference-app parity.
