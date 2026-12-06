# Show active Homebrew work in Apps → Updates

Build **0.8.540 /786** used the same Stop label while running a command and while reading its result from Homebrew. The Homebrew workspace already distinguished the two. Build **0.8.541 /787** gives Apps → Updates the shared stop control and shows three reported stages beside it. The command and resulting inventory have separate states. Where a package name is long, the status verb stays visible and the full name is available in the accessibility label. The update list and selected app retain their position.

## Verification

- In the native Homebrew interaction fixture, the Aurora Studio cask progressed through **Check setup**, **Run command** and **Verify result**. The actual control changed from **Stop** to **Stop check**, with corresponding accessibility values and Help. Clicking **Stop check** displayed **The command finished. Stopping the inventory check.** After cancellation the earlier 1.0.0 reading kept its **Verification stopped** label. A separate **Verify result** click confirmed 2.0.0 and kept the selected app available even though it left the list of reported updates.
- All 27 focused XCTest and 17 Swift Testing cases passed across Homebrew service, subprocess ownership, state and both workspaces. The mounted 900-point regression checks all three active labels in light and dark, the same native table and viewport during the operation and recovery, and the stationary Stop text anchor. Final verification reads the inventory without running the command again. The broader layout test covers ten workspace states at 900 and 1112 points in both appearances.
- Both prepared bundles passed strict, deep local signature verification. The native interaction fixture injects the cask and advances the three runtime phases in memory. This run performed no real Homebrew updates and measured no physical frame pacing or Homebrew subprocess latency.

[Phase renders in light and dark](../../dist/native/Comparisons/786-787/homebrew.html) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/786-787>)
