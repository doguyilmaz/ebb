# Browse the saved scan through macOS path aliases

Build **0.8.323 / 569** keeps Browse on the path recorded in the saved scan when a caller supplies another spelling of a macOS system path. In build 568, a `/var` request could fail when the same folder was recorded as `/private/var`. The mirror case also failed for `/tmp` and `/private/tmp`.

- The helper maps the supported spelling to the tree before lookup. Folder maps, Contents, and stored and folded small-file details return the same recorded paths. Existing Data-volume display mapping still applies. The lookup uses a fixed set of system aliases and component boundaries. It does not resolve arbitrary filesystem symlinks.
- The native Browse coordinator uses the recorded spelling before starting a chart request, so an alias shares the recorded path's in-flight read and cache. The response still has to match the admitted folder. The Storage map and Spotlight file actions derive the containing folder from the saved path and check that the originating scan still owns the presentation.
- Live reads from an identity-bound scan still check the opened source. The server regression replaces its own fixture directory and verifies that a request using the alternate spelling returns `scan-location-changed`, while the saved chart stays readable.

The change applies to reading saved results and native navigation. An existing scan continues to use its original paths and scan ID.

## Verification

- The HTTP regression initially failed on both alternate-spelling chart requests. With the fix installed it covers short and private spellings on both unbound and bound APFS scans, including a folder with spaces and `+` and a folded file with `#`. It rejects unrelated paths and custom aliases, and separates the stored chart from live contents after source replacement.
- A fixture saved by the signed 568 helper under `/private/var` was opened by both signed helpers without rescanning. Build 568 returned `outside-root` for five `/var` requests. Build 569 returned the original response for both spellings across the tree, Contents, children and large- and small-file details. The saved scan ID and tree-file SHA-256 matched.
- The native navigation test accepts the recorded result in both directions and opens either spelling from the same cache entry. The existing wrong-folder test still requires the response to match the requested folder.
- The full macOS Swift run passed 979 XCTest and 308 Swift Testing cases. Seven opt-in XCTest cases were skipped.
- The 30 Go test packages, static checks and race checks for app and server passed. `EbbNativeSmoke` passed against the packaged 569 helper, including Trash and exact-byte Undo, duplicate keeper verification and launcher ownership. Strict signature verification passed, and the recorded build 568 hashes matched.
