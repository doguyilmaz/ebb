# Return to the last result from Apps Updates

In build 704, reading installed versions again replaced the result in Apps → Updates. Homebrew’s own page kept its latest package result for the installation. A later change to a font or formula could replace the app result there as well.

Build 705 keeps the latest app result for each Homebrew installation during the session. **Last app result…** shows the action outcome, installation and time. **View app** selects the current inventory entry with the exact package identifier and leaves the query and filter in place. If the package is absent, **View in Homebrew** opens an **Earlier package record** with the previously recorded version. Package actions require a current installed entry. With no inventory, the inspector distinguishes that state from an observed absence.

## Verification scope

The mounted fixtures use controlled inventory and command responses. They exercise a version update that leaves the filtered list, a later inventory read, selection of another app and return to the updated version at 900 pt in both appearances. A separate test covers removal, a later non-app cask operation and refusal to follow an old result to the same package identifier in another installation.

The final source passed 55 focused XCTest cases and 56 Swift Testing cases. The full run before the final historical-record label change passed 1,108 XCTest cases and 348 Swift Testing cases, with seven opt-in cases skipped. The prepared bundle passed strict signature verification and its packaged helper passed six bound-source smoke scenarios.

The comparison catalogue pairs builds 704 and 705 and links the final light and dark renders. Foreground popover interaction, real Homebrew commands and physical frame pacing remain open for this checkpoint.
