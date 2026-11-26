# Homebrew review and confirmation

Build **0.8.338 / 584** carries the same package review into the Homebrew workspace and the Apps update route. The sheet keeps the executable, the current decision and both actions in place while the evidence scrolls.

| Before | After | Why |
| --- | --- | --- |
| Versions, affected apps and dependent packages used separate scrollers inside the same decision. | An evidence pane contains the package token, versions, consequences and rows. | One scroll reaches the whole review. |
| Installed and offered versions shared a line whose height depended on string length. | The installed and catalog versions have labelled columns with selectable values. | Longer values remain available when the catalog value and several installed versions differ. |
| A cask’s running status appeared inside its app list, with the reading area becoming busier while checks changed. | The decision strip says what is blocking confirmation and places Quit apps beside the reason. | The path from a live check to the decision stays visible when reviewing an app further down the list. |
| Removal and update notices scrolled with some of the metadata. | The executable stays in the heading and the outcome or recovery note stays above the buttons. | Reading a long list keeps the selected installation and the consequence of approval in view. |

## Verification

- Native mounted checks covered refresh, update, pin, unpin and removal. In both appearances, a blocked removal exposed dependent 70 and a long cask review exposed application 8 in their single scrollers. Optical text checks kept the action labels on the same reading line. The cask sheet stayed at **550 × 550 pt** through checking, running, closed, missing, busy and Demo states.
- The isolated [Homebrew interaction fixture](native-homebrew-live.md) opened the review with Space and returned focus to Review update on Escape. Tab moved from Go back to Update package. The simulated update displayed its preflight, execution and inventory check, then verified version **1.0.0 → 2.0.0** for the selected package. No host Homebrew commands ran.
- The focused Swift run passed **92 tests**. The full run passed **1,304 tests** with seven skips. The prepared bundle and its bound-scan smoke check passed. Physical trackpad pacing, spoken VoiceOver, and real Homebrew package or installation changes remain unverified by this check.
