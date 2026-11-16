# Selected-file duplicate search

Candidate **0.8.79 /325**, source `86bf4e8`, branch `feat/native-redesign`. Prepared path: `dist/native-refined/Prepared/0.8.79-325/ebb Refined.app`. Implementation begins at `6056f88`. This is a bounded extension of exact-content matching, not perceptual similarity or an arbitrary unscanned-location search.

## Behavior

Duplicates offers **All files** or **Copies of a file…**. The native file chooser selects one regular local file in the current scanned folder, at least 1 MiB. Choosing the file does not read its content or start a search. **Find copies** explicitly starts the work. A selected subfolder must contain the reference file; changing to an unrelated folder is refused with an explanation. Native `/private/tmp` aliases are normalized against the recorded scan root.

The engine only considers eligible files of the reference's scanned size. Sample matches are followed by full SHA-256 comparison. A same-size file with matching ends but different middle bytes is not a match. Results contain only the selected reference's group, and keep that selected file by default. The result records the reference, searched root, timestamp and skipped candidate count. Missing or changed references fail the operation rather than producing an unrelated group or an empty success. Candidate read/change failures are counted and disclosed; an incomplete search never says that no copies exist.

The native client requires `duplicate-reference-search-v1` and omits the broad-search size threshold for a reference request. Legacy results still decode, and unsupported helpers cannot receive a fallback reference request. One-file results use the full comparison width; previous type/name filters cannot hide that sole matching group. Compare and Groups, keeper choices, guarded PNG/PDF previews and the existing engine-derived verified review protocol remain available.

## Read and removal boundaries

The reference must resolve to the current scan tree, be a regular file inside the selected directory, and satisfy the existing directory/hardlink/shared-clone eligibility policy. Darwin establishes and checks the process policy disabling materialization of dataless files before content work. Native dataless metadata is refused. The selected location receives the existing native inspection proof before hashing and revalidation after it. Digest reads compare metadata around an `O_NOFOLLOW | O_NONBLOCK` open and around content reads; replacement or mutation invalidates the evidence. Only successful results replace the persisted result.

These checks are not a claim of comprehensive cloud-provider support or atomic protection against every concurrent writer. The actual Darwin policy getter/setter and synthetic dataless metadata were tested; no real provider hydration/disconnection matrix was run. Existing review and execution checks still determine removal authority. No user-data cleanup was performed.

## Validation

- `go test -race ./internal/dupes ./internal/app ./internal/server ./internal/clean` passed. The subsequent API test `TestReferenceSearchAPIKeepsTheChosenFileAndPersistsOnlyItsGroup` also passed under the race detector. Logs: `/tmp/ebb-reference-319-go.log`, `/tmp/ebb-reference-319-api.log`.
- Go fixtures cover the selected keeper, unrelated groups, same ends/different middle, missing/replaced/symlink/excluded/small/out-of-scope references, changed references during search, skipped candidates, cancellation, persisted reference identity and failure preserving the previous result/work lease.
- The broad native run passed 801 functions: 566 XCTest passes plus 235 Swift Testing passes, with two optional XCTest skips. This run preceded the final layout changes. Log: `/tmp/ebb-reference-319-native-full.log`.
- The final presentation revision passed 63 focused functions: 60 XCTest and 3 Swift Testing, zero failures. Log: `/tmp/ebb-reference-325-native-final.log`. Coverage includes legacy decoding, capability refusal, no reference size threshold, truthful outcomes, equal preview geometry in light/dark at two widths, stable busy-state panes, full-workspace result transitions and native rightmost-column bounds.
- Web generated request types were regenerated and `bun run typecheck` passed. No web presentation was redesigned by this change.

The two optional native skips are the separately supplied signed universal-binary fixture and the separately invoked owned-helper removed-app integration. Passing these checks does not establish physical frame rate, leak freedom, total security or final visual acceptance.

## Live QA findings

Native application capture became available again. Builds 320–324 exposed a real first-result presentation problem that fresh-mounted fixture renders did not reproduce: after changing search mode, some right-hand actions/content were not painted correctly until another layout interaction. Explicit pane/preview widths, measured native row edges and the native sizing proposal improved constraints, but were not sufficient to mark the live defect fixed. A retained hidden matching pane was also insufficient and was removed. The current revision gives the completed result its own page layout identity while preserving search options in the external choices owner.

On build 323, the isolated app successfully selected the owned PNG through NSOpenPanel, returned only its two identical copies, kept the selected original initially, loaded both 640 × 360 previews, changed the keeper and retained both previews/selection through Groups → Compare. **Review match** showed exactly the now-extra original file. The review was discarded; no Trash action was executed. Repeating the same reference search worked. These functional observations do not waive the first-result drawing defect.

On **325**, the first reference result painted both previews, right-hand review/expand/Finder actions and Keep controls correctly. The same PNG/keeper/Groups → Compare journey passed again, with warm previews retained. The single-match review again contained exactly the extra original and was discarded without execution. Clearing the selected reference and running a general search restored the three expected groups. Its immediate capture showed partial painting, but a subsequent capture **without any intervening UI interaction** showed the complete correct layout. Persistent overflow is no longer observed in these final settled states; this is not evidence of flawless first-frame rendering or measured motion/FPS. Further transition profiling remains required.

Release build and strict/deep ad-hoc signatures passed. The isolated QA app was closed at the end. Eleven preserved normal/comparison applications retained their executable/helper/plist bytes and identities, and valid signatures; the current prepared candidate also retained its full fingerprint. Eight owned PNG/PDF/installer sample files stayed byte-identical. The installed service was not changed. [Machine-readable evidence](native-duplicate-reference-search.json) records source/package hashes, validation scope, preservation and identity-checked cleanup of the completed release/render intermediates. Reusable debug/SDK caches and comparison applications remain.

Earlier comparison packages are retained for inspection, including failed presentation attempts; they are not all recommended versions. The normal candidate can still attach to the installed legacy engine: the selected-file capability requires an updated engine and the isolated QA session used this candidate's bundled helper. This checkpoint did not migrate the installed daemon.

## Native fixture renders

![Reference comparison, smaller light layout](images/reference325-reference-1112-light.png)

![Reference comparison, larger dark layout](images/reference325-reference-1292-dark.png)

These are mounted SwiftUI/AppKit test renders, not captures of user files or the live QA session. Deliberately unstamped/disconnected fixture data explains the disabled review and preview state. Live PNG previews and review outcomes are described separately above.

## Remaining scope

Arbitrary unscanned-file/location intake, similar images and nonidentical PDF comparison, full cloud/external-provider safety, the earlier multi-page PDF and Apps/helper live journeys, physical responsiveness/leak profiling and product-wide premium composition remain open. The broader redesign and reference parity goal remains active.
