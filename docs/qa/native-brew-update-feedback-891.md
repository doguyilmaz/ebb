# Homebrew update feedback in build 891

Stopping the first inventory read now leaves its stopped status and retry action visible in Apps → Updates. Stopping review preparation explains that the package command has not started. If an approved command fails during execution, ebb marks the affected row, keeps the exit details available and offers to recheck installed packages. That action reads the installed version without running the update again.

The 900 pt Updates header shows the complete follow-up instruction and the Verify result button. Both appearances and the 1,112 pt layout passed the mounted layout tests. [Previous narrow window](../../dist/native/Comparisons/889-890/verification-light.png), [new light window](../../dist/native/Comparisons/890-891/verification-light.png) and [new dark window](../../dist/native/Comparisons/890-891/verification-dark.png).

The native Homebrew fixture replayed two journeys using the production desktop views. In the failure case, the selected package reported the command error and a fresh read confirmed version 1.0.0. In the success case, the tester selected another package during the update, then returned to the original app and its verified 2.0.0 result. All 17 failure-path and 24 success-path steps passed. The fixture supplied the package service, so these runs made no changes to host packages. [Failure replay](../../dist/native/Comparisons/890-891/failed-command.json) and [success replay](../../dist/native/Comparisons/890-891/verified-upgrade.json).

The focused Brew and AppUpdate suites passed 61 XCTest cases and 64 Swift Testing cases. The prepared release bundle passed strict recursive signature verification. Real operations across two Homebrew installations and frame pacing during package work remain open.
