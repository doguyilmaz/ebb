# Apps file menu and removal selection

Prepared **0.8.174 /420** from `f68ced8` and `86ce61b`.

On build 419, Keep these files could reselect every eligible file in a group if one file was deselected after the menu opened. Select for removal could clear a group if the remaining files became selected meanwhile. An earlier menu could act again when selection was reenabled or when a filter returned to exactly the same AppKit node.

The removal menu now captures the operation it displays and the current selection revision. Changes to the inventory or visible rows retire earlier removal commands. Suspending selection also retires them. Commands still require the current node and its eligible paths. Keep removes those exact paths from the selection, and Select for removal includes them. Repeating an already satisfied operation leaves the selection as-is.

Native menu tests reproduce both inversions and the two retirement cases. They verify the fresh command after a filter round trip, preserve an unrelated selection, and confirm that a protected file offers Copy location and Show in Finder. The 44 focused tests include Apps inspection ownership, filter scope, layout, expansion and scroll restoration.

## Scan location editor

The initial full Swift run reproduced the Settings scan-location text field dropping from 34 to 24 points at both supported test widths. The Scanning pane now uses the same AppKit editor as the other Scanning inputs with a fixed height and a flexible width. The strengthened regression uses the native field editor to type a slash and a Unicode path, clears the field, and applies a folder chooser result while the field remains active. It checks the field frame, the Choose folder text position and the same mounted input. All 16 focused Apps and Settings checks passed.

## Packaged validation

The final full Swift run passed 1,058 tests with seven opt-in skips. The Go race run passed 10 cases across the app and server packages. Three isolated probes ran against the exact packaged helper. The installed-app probe verified current review authority, shared and replaced metadata refusals, and exact Trash and Undo for approved test files. The absent-app probe verified that historical helper definitions stayed kept and that reinstall retired an earlier plan. The native store and FSEvents probe verified empty initial selection, approved data-only Trash and byte-exact Undo, and watch shutdown. Each probe used an owned test home, kept the global scan absent and removed its fixture after its processes exited.

Strict signature verification passed. All 730 hashes across 146 earlier comparison bundles matched. Removing idle owned build scratch released 1,373,249,536 allocated bytes.
