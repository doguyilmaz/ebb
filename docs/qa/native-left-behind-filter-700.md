# Left behind app search and open inspection

Build **0.8.454 /700** filters the earlier-app list while keeping the selected app and its file check open. The list shows the number of matches and indicates when the open app falls outside the search. Clearing the query reveals the selected row again. Choosing a different row changes the active app.

The application watch still owns candidate membership. A refreshed watch that drops the active candidate clears the selection while a search is active. To admit an inspection request, the store checks the current selection and exact app path. The detail pane binds its report to the same watch session, candidate and path.

## Compare 699 and 700

In **Apps → Left behind**, use a watch fixture with two earlier apps and an existing file check. Select a file for review in the first app. Search for the second app and then for a name that matches neither. Check the detail pane and selected file, then clear the search. The compare catalog links both builds and captures the filtered 700 state.

## Verification

All 31 focused native tests passed. In light and dark the same AppKit outline stays at the same bounds for both filtered states, with the selected file and check ID preserved. Clearing search highlights the active app again. A watch update that drops the candidate clears the active selection. An action from a superseded detail cannot restart its old app check.

The prepared app passed strict signature verification and five bound-scan smoke checks. The sandboxed store test used the same bundled helper to observe an app disappearing through FSEvents, inspect the exact data scope, move only the reviewed preference to Trash and restore it byte for byte. The separate helper configuration stayed in place. The macOS console was locked, so foreground pointer and frame timing remain open.
