# Distinguish a Steam shortcut from its game in Apps

Build **0.8.552 /798** identifies a macOS bundle whose declared executable is a short shell wrapper containing a single literal Steam launch command. Apps labels the measured bundle as **Shortcut** and names it in the Trash selection summary. App details shows the Steam app ID and any evidence from the default Steam library.

The bounded metadata read checks the exact manifest filename and its direct AppState identifier. The manifest can name a single directory under that library's `common` folder. The folder is shown only after its location is verified. Missing, conflicting and unreadable metadata leave the shortcut ID available. The helper never executes the wrapper. The new evidence supplies no app, file or folder targets to the removal plan.

Mole distinguishes a launcher bundle from game storage. Pearcleaner uses the launcher ID for Steam manifest matching. The evaluated revisions are recorded in the [discovery comparison](../NATIVE-APP-DISCOVERY.md).

## Verification

- An owned fixture verified a valid executable, exact game directory and manifest, an ID mismatch and a symbolic-link manifest. The planning test admitted the bundle and refused the manifest, game path and save file. Literal-shell and manifest parser cases cover separate commands, malformed quotes, unknown tokens, conflicting fields and traversal. All 1,386 Go tests in 35 packages passed, along with the focused race run.
- 45 XCTest and two Swift Testing cases passed. Mounted App details tests cover the earlier check marker, the exact game ID and the game-folder label in a 450 × 390 panel in both appearances.
- The signed 797 and 798 apps used the same 1380 × 900 fixture window. In 798, **Review removal…** opened one exact `Harbor.app` Trash item and the confirmation checkbox stayed unchecked. Discard returned to Apps. Changing the ID inside the manifest and selecting **Check again** retired the earlier game path. After restoring the controlled edit, all four fixture files matched their original SHA-256. The app and its helper exited without a global scan.
- The packaged helper passed the existing owned-app inspection, review, reset, Trash and Undo checks.

Coverage is limited to the default library of the inspected account. Additional Steam libraries, game size, installed games without a launcher and game or save management remain open.

[Before and after screens](../../dist/native/Comparisons/797-798/steam.html) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/797-798>)
