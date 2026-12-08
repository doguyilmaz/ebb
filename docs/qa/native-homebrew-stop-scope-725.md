# Homebrew stop controls and result verification

Build **0.8.479 /725** shows **Stop check** while reading the installed inventory after a Homebrew command. When that command has finished, the panel says so while the check stops. A later read-only verification uses the same stopping heading and keeps the package result unverified until an inventory read succeeds.

Stopping during the command leaves **Result needs verification** on the named package, its inspector and the shared workspace status. The earlier inventory remains visible. The next **Verify result** reads the installation that owned the review. If it observes the reviewed version after the command was interrupted, the outcome is **Reviewed version found**. If the command had finished before verification stopped, the same observation can confirm **Updated**.

## Compare 724 and 725

The mounted comparison holds the same formula update at either the command or the inventory-check phase. Both builds use the same 900 × 704 pt workspace and generated package inventory. In the command case, compare the formula row after stopping. In the inventory-check case, compare the top status while the check is stopping. [Local comparison catalog](native-comparison-catalog.md).

## Verification

The earlier source reproduced both errors in the mounted workspace. After stopping during the command, the package still displayed **Update available**. While stopping a final check, the status said **Stopping Homebrew** and omitted the completed command.

The updated test checks the rendered **Stop check** action and the completion caption, and keeps the same package and copy of the inventory through each interruption. It also stops a subsequent verification read, verifies that the original result remains pending, and then reads the new version. The package command runs once in the fixture. The Homebrew and Apps Updates selection passed 56 XCTest cases and 60 Swift Testing cases. It includes the existing owned-process checks with a temporary executable and generated package files.

The prepared app passed strict signature verification. Its packaged helper passed six isolated scan and duplicate controls.

The scene captures are mounted AppKit views. The session was locked, so foreground interaction, timing and operations against the host Homebrew installations remain open.
