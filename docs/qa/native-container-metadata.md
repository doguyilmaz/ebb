# UUID container metadata and exact review

Prepared **0.8.112 /358**, source `c3e17c5` on `feat/native-redesign`. [Source/package/verification record](native-container-metadata.json). This implements the initial UUID-container adapter in workstream 4 and preserves all seven parent workstreams.

## Discovery and user experience

The previous discovery matched immediate Library directory names to app identifiers. A UUID-named container does not expose that identity in its name. The new adapter reads `.com.apple.containermanagerd.metadata.plist` only inside immediate UUID-shaped entries of the configured home's `Library/Containers`. It matches the top-level `MCMMetadataIdentifier` **exactly** to the selected app's identifier. A prefix, extension identifier, case variant or guessed display name does not match this adapter.

The native file list keeps these entries in **Containers**, with a readable title using the UUID's beginning and ending and the recorded app identifier alongside it. The relationship inspector explains that the container can contain documents and settings. Its identifier and location occupy bounded, selectable rows; the metadata source's exact path is available through the identifier label's help/accessibility hint. Long identifiers no longer expand into a paragraph. [Light example](native-container-metadata-light.png), [long identifier, dark](native-container-metadata-long-dark.png) are component-host renders, not live app screenshots.

These new associations start **unselected**. A complete eligible inspection permits deliberate exact-container review through the existing private inspection/plan flow. Another installed copy with the same identifier, an incomplete catalogue, Apple/system protection, unreadable/native-protected data or a historical absent-app identity keeps the location out of removal eligibility. Historical matches remain visible with their explicit uncertainty. Metadata describes an association; it is not a claim of exclusive ownership or a new public-client removal grant.

The implementation uses the documented field/path observed in [Mole's pinned UUID-container check](https://github.com/tw93/Mole/blob/ee7be609c70a568d7bc386b1442963f47c6a33ed/lib/core/app_protection.sh#L1028). No reference code was copied or executed. This is one adapter, not Pearcleaner/Mole parity or a full reference review.

## Read and review boundaries

- Canonical-home identity is retained; all metadata ancestors and leaves are opened without following symlinks. Native provenance rejects sync roots, mounted target roots and undownloaded data before content reads. Metadata must be a single-link regular file, at most **64 KiB**.
- Discovery is bounded to **4096 immediate entries**, **4 MiB** of metadata reads, **8 MiB** of retained private provenance and a **2-second cooperative deadline**. Existing combined limits remain **512 related results /1 MiB of related text**. Incomplete/unavailable sources produce located issues and do not erase other positive matches. These bounds are not a hard timeout for a blocked OS call or a whole-app performance claim.
- XML and binary plist decoding uses the existing in-process native property-list path on macOS; no `plutil` process runs. XML duplicate/case-alias identifier keys are rejected. Binary input uses Foundation's dictionary semantics; this delivery does not introduce an independent binary-plist parser or claim validation of every malformed binary representation.
- Only the identifier and exact metadata path are public. Container contents, unrelated plist keys, digests and inode/ancestor proof data are not exposed by discovery. The private fingerprint includes the metadata digest, and private container/metadata observations are revalidated at review/refresh. Returned summary references are cloned.
- The exact measured container is the review scope. Its parent, arbitrary descendants and metadata file do not gain separate authority. The ordinary selected-scope walk and current protection/approval checks still apply. The existing no-follow bounded reader was extracted from the browser-registration adapter without broadening its policy; browser regression coverage remains passing.

## Verification

- **All 30 Go packages pass**, including the generated API contract. The four affected apps/app/clean/server packages also pass their full race suites.
- Nine new Go test functions cover exact identity versus lookalikes, shared/incomplete catalogues, unavailable/linked/FIFO/directory/hard-linked/oversized metadata, duplicate XML keys, changed metadata/public references/root substitutions, entry/byte budgets, canonical homes/cancellation, exact inspection selection/private copy isolation, historical kept associations and native binary plist decoding.
- **20 native XCTest functions pass**, including three new container tests plus existing browser associations, initial selection, kept-files and outline lifecycle checks. Four light/dark ×normal/long component states retain the 400-point inspector width and stay within the existing height budget; painted identifier and location labels remain visible.
- No real user container, app or Homebrew installation was modified. The native acceptance gate remains open: the last QA-window acquisition in357 returned `cgWindowNotFound`; no live358 interaction is claimed. Controlled fixture evidence does not establish whole-app leak freedom or exhaustive filesystem/provider safety.
- The TypeScript addition is optional and generated from Go. The previously recorded missing pinned web dependencies still block the web typecheck; generation/API contract checks do not replace it.

Embedded-component identifiers, broader metadata/container formats and roots, real large-library performance, live saved/current app journeys, actual cloud/offline/provider behavior and full reference-feature parity remain open. Container metadata matching does not establish that all remaining background-service plists belong to an app or should be removed.

## Packaged fixture and preservation

The exact358 packaged helper passes the extended owned-app fixture: native binary metadata association, refusal of parent/descendant/metadata-file selections, metadata-change rejection after approval, container-only Trash with the application retained, and byte-for-byte Undo of both metadata and the contained document. App +preferences +cache +browser registration +container removal/Undo also passes, preserving unrelated browser registrations and declared shared group data. Existing signing-change and browser-registration refusal/recovery checks continue to pass; no global disk scan is created.

Packaging and strict deep signature verification pass. The normal target and running QA354 remain unchanged. All **84 earlier comparison bundles /420 recorded files** are reverified with the source and retained QA artifacts after unused owned build files are removed. These are isolated application-mode fixtures, not an OS-enforced security-audit sandbox or a complete security audit.

After an open-file check, the unused owned build, Go-cache and render directories were removed: **1,825,603,584 allocated bytes /16,200 files**. The source, prepared package, two retained renders and all 84 prior comparison bundles were hash-checked again after cleanup.

## Later live acceptance

QA361 subsequently verifies the protected/incomplete-catalogue association path, native groups and evidence popovers, recheck continuity, and app-only review/discard. [Scoped results and remaining gates](native-app-associations-live.md). This advances the original blocked live check without claiming complete-catalogue eligible selection or full parity.
