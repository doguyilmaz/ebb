# Apps / Background Helpers references

Candidate **0.8.68 / 314**, final source `979d723`, following `75dd59f`. Prepared app: `dist/native-refined/Prepared/0.8.68-314/ebb Refined.app`. [Machine-readable evidence](native-app-helper-references.json).

## User journey and implementation

Live and saved Apps inspectors now have **Helpers…**. The native sheet lists configurations that reference the selected exact bundle path, with helper label, account/system scope and explicit program-file status. A disclosure explains the observed connection; **View helper** leads to the existing Background Helpers inspector. This keeps ownership explanations out of the app-file removal list and retains current file choices. The sheet has a fixed reading area and footer, search, explicit Refresh, inventory date and partial/failed-read states. A zero-result message describes the limited LaunchAgent/LaunchDaemon scope rather than claiming the app has no helpers.

`BackgroundApplicationReference` distinguishes a configured program path, an argument mentioning an app and a declared bundle identifier resolved by macOS. Multiple references survive in one configuration; a helper mentioning two apps can appear for either. Arguments are reduced to the app-bundle path; arbitrary argument values and environment variables are not retained in the relationship model. Parsing rejects relative paths, traversal components, control characters and overlong values. At most 16 arguments and 16 associated identifiers are inspected per configuration. Identifier lookups are cached within the five-second bounded inventory scan and check the remaining deadline before lookup.

The snapshot builds its immutable app-reference index on the inventory actor. UI matching uses exact observed paths, without name, prefix, case-folded or identifier-only joins. The Background Helpers inspector also exposes all recorded reference origins. Navigation clears unrelated helper filters and selects the actual configuration, without querying launchd or preparing a control request.

## Authority and limits

These are **configuration observations**, not signed publisher identity, current inode proof or exclusive ownership. A declaration or argument can be misleading. A path can refer to a missing/offline app or a shared component; none of those facts alone proves an orphan. The configured program's status is labelled separately from argument-file existence. The read timestamp describes the inventory, not a currently running process.

The Go scanner/removal protocol, `AppFileInventory`, selection/review grants, `BackgroundDefinition` and `BackgroundControlService` were not widened. No helper reference becomes removable or controllable through this join. Existing service controls independently reread/revalidate the definition/program and require their own review. Privileged/system removal, stronger signed/exclusive ownership, receipts, plugins/Steam, vendor discovery, other login-item APIs and complete reference parity remain unfinished.

## Verification

- Broad suite at `75dd59f`: **537 XCTest + 235 Swift Testing = 772 successful functions**, two optional XCTest skips, no failures. The skips are the optional signed-universal fixture and the owned-helper absent-store smoke gate.
- Final focused suite at `979d723`: **42 XCTest + 8 Swift Testing = 50 successful functions**, no failures. Includes provenance, bounded input, traversal/invalid identifier handling, exact-path versus sibling/other-volume/spoofed-title joins, fake-configuration read preservation, navigation without control actions, existing definition/control/lifecycle regressions and mounted app/helper layouts.
- Eight helper-sheet variants cover light/dark, normal/long/empty/partial results at **760 × 560**. Rendered-text checks verify heading, Done and the ownership explanation remain visible. Existing app-details and live-library layout checks also pass. Three final renders are retained below; they are component renders, not live screenshots.
- A seven-run debug stress measurement joins **6,000 configurations × 33 references**. Repeated full scanning took 49.87–50.82 ms; the final indexed lookup/join took **1.43–1.90 ms**, median 1.43 ms. The index is built once off the UI actor. This measures only the pure lookup/join; it excludes filesystem/Launch Services reads, index construction, full view rendering and physical frame timing.
- Release packaging and strict/deep signatures passed. Identity-checked owned release/render intermediates totaling 153,300,992 allocated bytes were removed; reusable debug/SDK caches and comparison apps remain. Prepared 314, previous 313 and normal 277 fingerprints remain unchanged after the QA attempt. Thirteen authored app/preference/helper fixtures and the installer remain unchanged. No file removal or service-control action was executed.

## Original live-capture limitation

**Follow-up:** The required live and saved Apps journeys, source disclosure, search/refresh, exact multi-app configuration navigation and retained app-file selection passed in326/327. See [completed live verification](native-helper-inspector.md). The original blocked attempt below is retained as historical evidence.

CUA launched the isolated QA app/helper, but native window access failed with **`Computer Use server error -10005: cgWindowNotFound`**. The same error occurred for already-running Finder, so this is not evidence of an ebb-specific launch failure. No window state or live screenshot could be obtained; button/sheet transitions, disclosure/search/refresh and exact navigation are **not marked live-passed**. Both identity-verified owned QA processes were terminated, and the private port was confirmed closed. Normal and Preview apps and the installed daemon were not changed.

Retained authored fixtures in the private SampleDisk provide three Studio references and two Helper references, including a nonmatching filename, an argument-only wrapper and a configuration referencing both apps. Next live pass must open Helpers from both library sources, inspect provenance, search/refresh, verify the original app-file selection survives closing, and navigate to the exact configuration without executing a service or removal action. Mounted controls/tests are not a substitute for that pass.

![Native helper sheet, light](images/helpers320-app-helpers-normal-light.png)
![Long labels, dark](images/helpers320-app-helpers-long-dark.png)
![Partial inventory, light](images/helpers320-app-helpers-partial-light.png)

The broad premium redesign, physical smoothness/leak assessment and complete reference coverage remain active work. This checkpoint adds provenance and reduces UI-side work; it does not certify the whole application.
