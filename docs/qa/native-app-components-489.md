# Embedded components in Apps

November 25, 2026. Prepared app **0.8.243 /489**.

App details includes a Components page for login items, XPC services, plug-ins, extensions and helper apps declared inside the selected native app bundle. Each row gives the recorded name, kind, bundle identifier and an expandable exact location. The page distinguishes an empty check, a partial check and unavailable evidence. An earlier report stays attached to its own app identity.

The helper reads bounded immediate entries under Contents/Library/LoginItems, XPCServices, PlugIns, Helpers and MacOS. It uses the local property-list parser, rejects links and unavailable metadata, and binds the read to the selected bundle. The limits are 512 directory entries per root, 128 component attempts, 64 KiB per file, 2 MiB of read data and a two-second context deadline. The checked paths come from the standard macOS bundle layout. [Apple bundle layout](https://developer.apple.com/documentation/bundleresources/placing-content-in-a-bundle)

The inspection report carries component evidence separately from removal locations and approval proofs. A declared identifier confers no authority over external data. A bundled component remains part of its parent app and cannot be selected independently in its app-data review. The existing app-removal policy still applies to the parent bundle.

## Verification

- The engine tests cover a normal declaration in three categories, a linked component amid valid results, a linked Library parent, bounded directory reads, report-copy ownership and refusal of both the bundled component and an external identifier-matched cache.
- Nineteen focused Swift tests passed. They cover the light and dark native pane, incomplete evidence, earlier identity, older helper payloads and a bounded model.
- All 30 Go packages passed, as did Go vet, the race checks for apps, app and server, and the native integration smoke against the packaged helper.
- The full native run reported 903 XCTest cases with seven opt-in skips and no failures. All 277 Swift Testing cases passed.
- The isolated live app opened Sketchpad through Apps without a disk scan, showed three component categories, disclosed an exact login-item path, and showed the missing metadata path behind Check notes. Escape returned to the same app. Its ordinary removal review still showed three Trash actions and stayed unapproved. Discard preserved the original selection.
- A separate owned API inspection returned the same three declarations and one incomplete scope. Separate requests for the bundled login item and the external matching cache were refused. The isolated engine reported zero operations and saved reviews, and all 24 source file hashes matched.
- The 489 bundle passed strict signature verification and the 488 metadata, desktop executable and helper hashes matched.

This evidence covers immediate entries in the listed app bundle folders. Broader nested and historical relationships, live service registration and VoiceOver speech remain open.
