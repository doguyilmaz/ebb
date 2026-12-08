# Cleanup composition and review flow — 0.8.64 / 310

## Observed baseline

Live native QA of prepared 0.8.62 / 308 confirmed an eight-point mismatch between the category-list footer and the inspector footer. Checking a category made the multi-item review action appear in the distant workspace status bar. App-cache rows used separate title, description and safety lines with generous vertical padding, leaving only three complete items visible in the minimum window. The source showed independent 64- and 72-point footer values.

## Implementation

- One shared footer height for the outline, category inspector and item inspector; shared inspector-heading and navigation heights keep category-to-item transitions spatially consistent.
- A review-selection area directly below the native outline. It shows eligible selected count and estimated size, discloses selected items hidden by the current filter, and offers explicit Review selected and Clear selection actions. Empty, disconnected and busy conditions retain the same geometry.
- The local review uses only checked, currently eligible cleanup findings, including hidden selected findings. It does not adopt separately selected Browse paths. Existing global mixed-selection review, direct-item review and category review remain available.
- Category rows put the safety label beside the title, retain 14-point explanation text, show a separate size column and provide pointer feedback. Descriptions remain fully available in the item inspector. No extra nested cards or outer scrolling are introduced.
- Manual and ignored-only categories say there are no items to review instead of incorrectly describing every excluded category as guidance.

The existing native outline, location virtualization, explicit checkboxes, review/confirmation flow, engine ownership checks and cleanup authority are unchanged. No real-data deletion is part of this QA.

## Validation status

Final source `3d673f4` (following `efbeb70`) passed 30 focused native tests (11 XCTest + 19 Swift Testing) with no failures. The tests cover equal rendered pane/footer boundaries, a visible nearby review action with both review-button baselines aligned within two points, hidden-selection disclosure, concise category summaries, filtering, 10,000-item native outline virtualization, location preparation/cancellation and stale-client annotation ownership. At 1112 × 704, the outline retains 446 points and the populated location list 246 points. All 80 recorded fixture locations remain available.

Thirty mounted AppKit/SwiftUI component renders cover eleven full-page states in both appearances and eight loading/error/empty location panels. Inspected examples: [category](images/cleanup316-expanded-dark.png), [hidden selection](images/cleanup316-selected-light.png), [long title](images/cleanup316-long-dark.png), [normal](images/cleanup316-normal-light.png). These are component renders, not screenshots of live input. They establish geometry/legibility under the fixtures, not frame rate or a whole-app absence of leaks.

Live QA of the intermediate 309 package verified a two-item review (Setup-2.3.dmg and DiagnosticReports), including one item hidden by the current filter. The review was discarded, selections remained, and no cleanup execution was attempted. Visual review caught the remaining button-baseline mismatch despite equal panel boundaries. The final source moves Clear alongside selection information and reduces shared heading height from 114 to 98 points, retaining readable two-line titles. Final 310 native QA passed: category-to-item/Locations kept the shared regions stable; four complete app-cache rows fit at the default minimum window; both review actions were visually aligned. Inspecting Safari did not check it for removal. Checking Safari plus App caches, then filtering to Safari, showed two selected with one outside the filter. Review selected contained exactly com.apple.Safari and com.example.editor (7.3 MB). Discard preserved both selections; Clear removed both, including the hidden one. No removal action was invoked.

The isolated QA app was closed and its private port stopped. Strict signatures and package fingerprints for 308, 309, 310 and normal 277 were verified; the four authored PNG/PDF fixtures and installer hash were unchanged. The normal app and installed service were not replaced or restarted. [Machine-readable evidence](native-cleanup-refinement.json) records exact package hashes and scope.

## Disk preservation

All 28 earlier prepared comparison apps were preserved. Their 56 desktop/helper executables received lossless filesystem compression: 591,806,464 allocated bytes saved. Every file was checked byte-for-byte with SHA-256, and all app bundles passed strict deep signature verification before and after compression. This changes storage representation, not executable contents or versions. Normal installed/Preview apps were not changed. After all owned jobs and QA finished, identity-checked cleanup removed 444,088,320 allocated build bytes and 3,723,264 temporary-render bytes. The reusable SDK module cache and all comparison apps were retained. These measured operations are not a claim about net free disk space, which also changes with other host activity.

## Open scope

This is a focused cleanup interaction/composition pass. The broader premium brand redesign, reference feature parity, removal ownership gaps, similarity and multi-page duplicate features, optional cloud/external-drive support and measured whole-app performance remain open in [the redesign workstream](../NATIVE-REDESIGN.md).
