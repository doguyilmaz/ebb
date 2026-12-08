# Helper inspector and completed Apps relationship journey

Candidate **0.8.81 /327**, source `2486a045fd5262c7911b22668fa396d8a944b888`.

## User-facing changes

The helper inspector now separates identity, observed program status, checked startup/session status and file locations. Program and configuration use the same file-row dimensions, alignment and Finder affordance. Long names/paths no longer create a wall of large text; exact path text remains selectable and available in help. Relative program paths do not enable Finder navigation. Program-file availability is still distinct from macOS registration, a running process and verified ownership.

The app-specific helper sheet reports filtered counts (`1 of 2 references`), rather than leaving the total beside a filtered list. Expanding a single-source relationship no longer repeats its source heading. All recorded sources, paths and the ownership limitation remain available. No discovery, launchd operation, removal selection or review authority was widened.

## Live verification

The previously blocked Apps → Helpers journey was exercised in the isolated326 package before changes:

- Studio from the live library showed three configurations; Helper from the saved disk inventory showed two. The shared configuration appeared under both apps with the appropriate program/argument provenance.
- Search and Refresh retained the selected filter. Closing the sheet retained Studio's two selected data files and unchecked bundle.
- View helper navigated to the exact `ebb-320-multi.plist`, whose program belongs to Helper and argument references Studio. Both origins appeared in its inspector. Back to Apps preserved the selection.

The final327 package then passed filtered-count, single-source disclosure and inspector verification. Both file rows were fully visible and aligned in the live window. Selecting the authored relative-program fixture disabled only its program-location Finder button; the configuration action remained available. Back to Apps retained zero selected files and disabled removal review. The QA app/helper were closed afterward. No service status/control command or Trash action was executed against the host; Demo controls remained disabled.

## Tests, measurement and preservation

- Final `swift test --filter Background`: **39 XCTest + 8 Swift Testing = 47 successful functions**, zero failures. Includes source/path matching, lifecycle/cancellation/control ownership, inventory caching, list anchors, native workspace/review layouts and the new inspector render checks.
- Eight inspector variants cover 555/767-point detail widths, light/dark appearances and normal/very long names and paths. Required file/status/action labels stay visible. Program/configuration headings align within one point using actual painted pixels. The initial OCR-only check falsely reported a 2.186-point difference; its render was inspected and the approximate word-box assertion replaced with the stricter pixel-edge check, without dropping visibility requirements.
- A seven-run 6,000-configuration × 33-reference indexed join measured 1.015–1.809 ms. This is a bounded pure matching measurement, not filesystem cost, input latency or physical FPS.
- Release/strict deep signatures passed. Thirteen prior packages and 21 authored fixture/installer files remained unchanged. Approximately 126 MB of identity-verified finished release/render intermediates were removed; reusable debug data and comparison applications remain.

[Machine-readable evidence](native-helper-inspector.json). Mounted fixture renders: [narrow light](images/helpers327-inspector-555-light-normal.png), [long dark](images/helpers327-inspector-767-dark-long.png), [full workspace](images/helpers327-helpers-loaded-dark-1112.png). These are component captures; live observations above came separately from native app interaction.

## Remaining scope

This completes the earlier blocked relationship-navigation QA, not real-host service mutation or complete Pearcleaner/Mole parity. Strong signed/exclusive ownership, privileged/shared-helper removal policy, broader login-item discovery, product-wide premium design and physical performance/leaks remain open. The duplicate first-frame/mounted-paint concern and pending Cleanup singular-location wording also remain recorded in the main workstream. The full goal stays active.
