# App removal: source coverage review

Reviewed against ebb `c6de5de` on November 16, 2026. This is a focused source comparison, not exhaustive reference parity, a completed security audit or a reproduction of the owner's specific leftover plist. No reference program was executed and no source/assets were imported.

References remain pinned to [Pearcleaner 7724df7](https://github.com/alienator88/Pearcleaner/tree/7724df7111bff82ae243301cf701992ef05ecf19) and [Mole 4abf105](https://github.com/tw93/Mole/tree/4abf1058879572bb4c073685efc3572b552bf248). Previously cached full-checkout directories contained no files when rechecked; their existence was not treated as source evidence. Required files were retrieved at the pinned revisions; hashes are recorded alongside this review.

## Confirmed coverage differences

| Area | Source evidence | ebb consequence / required work |
| --- | --- | --- |
| Host-specific preferences | Pearcleaner's `Locations.swift` includes `Preferences/ByHost`; Mole's `app_protection.sh` enumerates bounded preference candidates there | `internal/apps/apps.go:places` only includes immediate Preferences. Both saved-scan matching and targeted discovery share this list. ByHost is a confirmed discovery gap, not evidence of unsafe deletion. Add exact identity-bound candidates with sibling-ID/overlap/link/change tests before enabling review. |
| Nonmatching LaunchAgent names | Mole's `mole_uninstall_launch_agent_owned_by_app` checks a launch program inside the selected bundle for labels beyond the exact bundle ID | ebb app discovery matches plist filenames; `BackgroundApplicationResolver` separately derives presentation hints from program paths, arguments or associated identifiers. The two flows are not joined. Show relationship provenance and freshness; a hint must never become removal/control authority. |
| Shared/system helper locations | Pearcleaner's locations include shared LaunchAgents, LaunchDaemons and privileged helpers; Mole has separate system-root service handling | ebb's app-data discovery is home-relative. Native Background Services inventories broader locations, but shared/system definitions remain outside app-removal selection. An explicit reviewed privileged workflow is still missing; do not silently widen home-scoped grants. |
| Removed-app helper history | ebb `related_candidates.go` marks historical LaunchAgents and Application Scripts uncertain even when their filename matches | Deliberate retention: `app_inspection.go` keeps uncertain locations and `Selection` rejects them. Explain the historical relationship and expose review separately. This does not establish why Pearcleaner retained any particular user plist. |
| Vendor/nested data | Pearcleaner's `AppPathsFetch.swift` has bounded deeper Library search and configurable name/identifier sensitivity; Mole has vendor/product nested matching | ebb lists immediate configured Library entries plus documented Chrome/VS Code defaults. Additional vendor layouts remain missing. Preserve exact child locations, overlap checks and bounded work; broad vendor/name matching is discovery evidence only. |
| Receipt-discovered sibling apps | Mole `batch.sh` checks receipt-derived nonstandard application paths when assessing sibling ownership | ebb's current related claims use its application catalogue and documented defaults. Receipt-aware discovery is not implemented here; a complete configured catalogue is not a proof that every app on the Mac was found. |
| Configuration references after removal | Mole `config_refs.sh` reports path/line references without exposing configuration contents or deleting those configurations | No equivalent app-removal follow-up is present in ebb. An opt-in native inspection can report locations, never credential-bearing lines, and must keep the original configuration unchanged. |
| Steam and plugin families | Pearcleaner's location inventory and Steam-specific path handling cover dedicated game/plugin categories | ebb lacks corresponding dedicated identity/ownership workflows. Keep these as explicit product gaps, not generic filename matches masquerading as parity. |

## Current safeguards traced in ebb

`related_candidates.go` binds discovery to an owned catalogue/bundle read, bounds directory entries and retained candidates, records unavailable/link/offline cases, and separates relationship, sharing and uncertainty. `related_claims.go` checks other catalogue apps and documented overlapping locations. Group-entitlement candidates stay shared. `related_proof.go` repeats catalogue/discovery validation before reuse.

`app_inspection.go` excludes shared/uncertain/Apple-related data from eligible scopes, verifies physical/display identity, preserves mount/sync/offline boundaries and only admits exact measured selection members. `internal/app/app_inspection_plans.go` refreshes selected scopes before execution. These are source-traced controls; this review does not certify all concurrent filesystem behavior or all real-world ownership cases.

## Implementation order and required evidence

1. Add ByHost discovery without granting parent-folder deletion. Cover exact app, similarly prefixed app, helper ID, duplicate installation, malformed suffix, symlink and stale discovery. Nested place lookup must select the most specific matching root: the current claims loop stops at the first prefix, so merely appending ByHost after Preferences would miss overlapping claims.
2. Add a shared, read-only relationship model between Apps and Background Services: origin, selected bundle identity, configuration identity, program-path evidence, last observation and an honest unresolved state. Arbitrary argument mentions are presentation hints only. Keep administrative controls and removal authority separate.
3. Extend discovery with explicit per-location rules and resource bounds; measure completeness against fixtures for vendor layouts, receipts, plugins and Steam. Add a post-removal kept-reference summary without automatically editing user settings.

The owner's no-data-loss constraint takes precedence over counting more matches. None of these differences is labelled a confirmed vulnerability. Full reference review and complete feature parity remain unfinished.
