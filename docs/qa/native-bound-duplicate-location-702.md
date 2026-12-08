# Exact copy search on a saved location

Build **0.8.456 /702** reads exact-copy and reference-file search content relative to the verified saved scan directory on macOS. Relative opens reject symlink traversal, other devices and nonregular or online-only file descriptors. The saved source is checked again before the result can be saved.

When the app observes a disconnect, Exact copies shows the location status and offers **Check connection** when the original location can return. The previous matches remain visible. New disk searches and duplicate reviews wait for the location to be verified. The separate folder search retains its own location checks.

## Compare 701 and 702

With a saved bound scan and a previous exact-copy result, disconnect the original location. In 702, the existing result remains visible and the unavailable state appears above it. Reconnect the original directory or volume and check the connection before repeating the search. A different directory at the same path requires a fresh location selection.

## Verification

A Darwin descriptor test rejects a symlink ancestor and confirms that a relative read still reaches the original file after its root moves. An application test replaces the root between duplicate sampling and hashing, and verifies that the previous duplicate result stays byte for byte intact. An addressed reference search rejects the changed root before starting. Both regression tests also passed with the Go race detector.

The app, duplicate, walk and server Go suites passed. All 28 focused native tests passed, including the disconnected status, earlier matches and connection control. The helper from the prepared app passed six sandbox smoke checks, including a search that finds the two exact fixture paths, a typed HTTP refusal after replacement and retained previous matches. The app passed strict signature verification. Physical removable media, live provider transitions, and large-library timing remain open.
