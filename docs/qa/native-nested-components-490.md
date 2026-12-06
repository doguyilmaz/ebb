# Nested app components

November 25, 2026. Prepared app **0.8.244 /490**.

Apps → App details → Components now follows standard component directories inside verified bundled components. A child row names its immediate enclosing component and discloses its exact path. Same-named components keep separate paths and identities.

One observation shares a four-level depth limit, 128 component attempts, 512 entries per directory, 4,096 entries across the bundle and 2 MiB of metadata reads. Linked and different-volume objects produce partial evidence. The helper rechecks metadata and enclosing directory identity after walking a branch. Report-cache accounting includes the component names, paths and notes.

The wire format adds an optional parent path. Older reports without it retain their original presentation. Component declarations stay separate from removal locations.

## Verification

- Six focused Go cases cover parent paths, depth limits, different-volume refusal before reading bytes, linked metadata, missing scopes and independent removal eligibility.
- Nineteen focused Swift tests passed, including the older payload shape, parent-path ownership, and rendered light and dark panels. The first two cards show the child’s enclosing app without opening a disclosure.
- The packaged app opened the fixture without a disk scan. The native pane distinguished two XPC services named Render and Export, expanded the nested service’s complete path, and showed the exact path of an unreadable nested extension. Escape returned to the same app and three selected locations.
- The packaged helper returned the exact nested and sibling identities. It refused separate removal of the nested service and the external cache carrying its identifier. All 24 original fixture files matched their SHA-256 hashes and no operations or reviews remained.
- All 30 Go packages passed. Go vet, race checks for apps, app and server, the packaged native smoke and the strict bundle signature passed. The prepared 489 metadata and both executable hashes matched.
- The full native run reported 903 XCTest cases with seven opt-in skips and no failures. All 277 Swift Testing cases passed.

The check covers conventional component directories in each verified bundle. Other package layouts, historical relationships and live service registration remain open.
