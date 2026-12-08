# Distinguishing duplicate copies in narrow rows

Build **0.8.458 /704** gives the filename and directory more room in Compare and Groups. For a group of copies, directory captions omit shared ancestors and summarize shared tails. Copies under different branches can therefore show **North Studio › … › Exports** and **South Studio › … › Exports** even when their filenames and immediate parent folders match. When space is tighter, a unique branch can stand on its own as **North Studio** or **South Studio**.

The decorative file icon steps out of narrow rows. The filename and original directory are available through native tooltip and accessibility information. Keep, Review and Finder retain their own columns. The amount uses a short form when the full recoverable label is too wide, with its meaning available through the tooltip and accessible name.

## Compare 703 and 704

Open **Duplicates → Compare** with an exact match that has long filenames and several copies. At the narrow content width, look at the stacked rows below **All copies**. Compare the visible filename and directory with the same match in the other build. Switch to **Groups** and expand the match. The directory captions should identify the same branches.

## Verification

Thirty focused native tests passed. The mounted outline test uses identical filenames and immediate parent folders in two branches. It verifies the rendered-width caption in Compare and Groups, Finder and keeper actions on the exact second path, and reuse of the same native row as the pane widens. The 703 and 704 captures use identical light and dark fixtures with long filenames. The prepared app passed strict signature verification and six sandboxed helper checks. Very long filenames can still truncate. Foreground pointer and frame timing remain open.
