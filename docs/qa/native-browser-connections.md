# Browser connections in Apps

Prepared **0.8.109 /355**, source `e6a9b39`, on `feat/native-redesign`. This implements an initial part of [the app-discovery contract](../NATIVE-APP-DISCOVERY.md), within parent workstream 4. All seven parent workstreams remain open. [Exact package, source and verification record](native-browser-connections.json).

## Behavior and boundaries

The selected-app check now reads bounded native-messaging registrations in four documented per-user roots: Google Chrome, Chrome for Testing, Chromium and Firefox. A registration can be discovered even when its filename differs from the app name or identifier. The program must point inside the selected app, and its current physical file must be verifiable before that registration is eligible for review. A matching prefix such as `Example.app.other` does not count. No browser profile is traversed, no program is launched, and extension-origin lists or arbitrary manifest fields are not retained in the report.

These roots and the absolute-path/stdio document format follow the primary [Chrome documentation](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging) and [Mozilla documentation](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Native_manifests). This is original implementation; no reference-repository source was copied.

Apps presents a separate **Browser connections** group with the browser name and the exact registration file. The existing explanation inspector shows the referenced program and explains that removing the registration can disable the connection. These entries start **unselected**, including eligible entries. Unavailable programs, duplicate app identities, incomplete catalogues and shared relationships stay kept. A reference is not a claim of exclusive ownership or observed running activity.

The review admits only the exact manifest. A registry/profile parent, sibling record or helper executable cannot be selected through this evidence. Private proofs bind the manifest digest, current file/program identity and ancestry; normal inspection and execution refresh recheck them. Changed evidence invalidates the review. The existing local-owner approval, Trash receipts and Undo path remain in use. The report is copied so public presentation metadata cannot mutate private inspection evidence. Retained proof memory is charged to both inspection and review caches.

Reads reject symlink leaves/ancestors, special or multiply linked manifests, undownloaded/synced provenance, oversized or ambiguous JSON, relative/traversing paths and duplicate/case-aliased program fields. The adapter checks at most 256 immediate entries per root, 64 KiB per manifest, 4 MiB aggregate manifest bytes and 8 MiB retained native proof data. Existing combined result/path limits remain. Its two-second deadline is cooperative, not a guarantee that a blocking filesystem syscall is preempted. Failed/limited sources produce partial status without erasing observations from other readable roots.

## Verification

- All **30 Go packages** pass. Full Apps and server race suites pass; the eight native-host test functions also pass under the race detector after adding entry/byte limits and FIFO cases.
- New fixture cases cover unrelated registration filenames, Unicode/quoted paths, prefix lookalikes, duplicate identifiers, incomplete catalogues, linked/absent programs, malformed/oversized/duplicate-key documents, linked directories/files, hard links, FIFOs, directory replacement, changed program/manifest bytes, canonical-home aliases, cancellation, private-report copying, exact scope and continued discovery after one failed registry.
- All **16 focused native XCTest functions** pass, including decoding older reports, unselected defaults, protected entries, native selection lifecycle, kept-file search, and bounded long-path presentation in both appearances. Visual inspection found an overlong target dominating the first render; target/location text now occupies at most two lines with full text available for selection and help. Final [light](native-browser-connection-light.png) and [dark](native-browser-connection-dark.png) component renders were inspected. These are non-key component hosts, not live-window motion evidence.
- The **exact packaged helper** passes the extended owned-fixture HTTP flow: catalogue without a global scan → app inspection → exact registration review → changed-registration refusal → connection-only Trash/byte-for-byte Undo → app plus data plus registration Trash/Undo. Registry parents, sibling manifests and helper executables are refused. Shared files and unrelated registrations remain unchanged. Every owned fixture is removed only after its helper terminates.
- Six packaged-fixture inspection requests took approximately **15.8–25.5 ms** from POST through ready response. This is a small local fixture observation, not a large-library benchmark or whole-app performance claim.
- The first full Go run caught stale generated web API types; regeneration corrected them and the final full suite passes. Web typecheck could not run because `tsc`/dependencies were absent. A frozen, script-disabled offline install confirmed the required dependency versions are unavailable locally; no network fetch or lockfile change was made.
- Packaging and strict deep signing checks pass. All **81 earlier comparison bundles /405 exact files** remain unchanged. The normal installed target and existing QA354 copy were not replaced.

Completed owned build/test/render artifacts and the partial offline-install directory were removed after all owned jobs terminated and open-file checks were empty: **1,672,855,552 allocated bytes**. Preserved app fingerprints were rechecked after cleanup; no global dependency cache or worktree was removed.

## Still open

Live native verification could not start: CUA returned `cgWindowNotFound` for the existing QA application by both bundle ID and exact path; its optional `launch_app` method was unavailable. Build355 has **not** passed live row expansion, selection, keyboard, recheck continuity or review-sheet QA. That is a delivery gate still to execute, not an app defect established by this tool error.

Additional browser/channel/system-wide/custom-profile roots, external native-host programs, post-removal historical registration discovery, saved-entry live journeys and large-library measurements remain in the contract. UUID containers, embedded identities, receipts, plugins and the other reference gaps remain separate work. This delivery does not claim exhaustive ownership, full security-audit coverage, zero leaks, full reference parity or completion of the redesign.

## Later live acceptance

QA361 subsequently verifies the protected/incomplete-catalogue association path, native groups and evidence popovers, recheck continuity, and app-only review/discard. [Scoped results and remaining gates](native-app-associations-live.md). This advances the original blocked live check without claiming complete-catalogue eligible selection or full parity.
