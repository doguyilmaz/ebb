# Select a Homebrew installation

November 25, 2026. Prepared app **0.8.246 /492**.

Homebrew discovers the standard prefixes. The native workspace footer offers a choice before the initial read and whenever another installation is available. A switch clears the old rows, selected package and list position before reading the new installation. The same workspace and table positions stay available while the list is read. The confirmation sheet shows the full executable path.

The service binds the inventory and commands to the selected prefix for the session. It checks availability and installation identity again at the appropriate operation boundaries. Losing the bound Homebrew raises an error and leaves the other installation available for explicit selection. Catalog freshness belongs to each executable, and switching invalidates the prior review. On Apple Silicon the Intel prefix runs with the x86-64 architecture through Rosetta. [Homebrew’s multiple-installation guidance](https://docs.brew.sh/Common-Issues#multiple-homebrew-installations).

## Verification

- The live native interaction harness opened `/opt/homebrew` with aurora-tools 1.0.0, switched to `/usr/local` with 1.4.0, and displayed `/usr/local/bin/brew` in the update confirmation. The selector was disabled through validation, update and the installed-version check. The simulated update verified 2.0.0. Switching back showed 1.0.0 in the original installation. Fixture state stayed in memory.
- Runtime checks reject a review from the previous installation and an installation switch during a live command. They confirm separate catalog freshness and explicit recovery after a selected prefix disappears. Desktop checks hold the read across selection changes and verify that the former package never repopulates the new installation’s inspector, even after a failed read.
- The full Swift run reported 906 XCTest cases with seven opt-in skips and zero failures, plus 283 passing Swift Testing cases. The final Homebrew run passed 53 XCTest and 35 Swift Testing cases. All four paired light and dark renders at 900 and 1112 points kept the table at the same origin and height with the selector present.
- A one-shot read through the production Swift service on this Mac discovered `/opt/homebrew` and read 191 installed items in 1.921 seconds. The Mac has one Homebrew installation. Package updates and removals used fixtures.
- The signed packaged helper passed native integration smoke with an isolated fixture home. The 491 metadata, desktop executable and helper hashes still match.

An actual dual-installation update through Rosetta, custom prefixes and persistence across app launches remain open.
