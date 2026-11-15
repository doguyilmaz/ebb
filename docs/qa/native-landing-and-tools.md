# Landing fit, persistent tools and architecture details

Source commits `251ff85` and `b076270` add native architecture observation and the latest landing/navigation refinements. This is a checkpoint in the broader UI/UX and reference-feature work; chart interaction performance and the overall brand/craft review remain active.

## Resulting behavior

The default Storage pane has no outer scroll view. Its chart height adapts to the available content area while text sizes, the capacity ring, review action and all seven age rows remain visible. The supported minimum window content is 1200×740; after the 88-point navigation and 36-point footer, the Storage pane is 1112×704. At the larger default content size, it is 1292×864. Opening **More about this scan** deliberately introduces scrolling for the additional categories and previous-scan comparison. No feature or detail was removed to obtain the initial fit.

**More** now switches the existing 88-point rail to persistent tools. Insights, Homebrew, History, Removed files, System activity, Maintenance and Background items are direct buttons, with a short label and full accessible name/help. **Back** returns to the previously visited primary page. Menu/command/search navigation into a tool also selects this bank; Settings preserves the current bank. The rail stays the same width, so switching banks does not change the content's horizontal frame. All thirteen sections remain reachable. Focus and pointer feedback use the existing quiet selected treatment; navigation has no added delay or transition.

The Browse chart's Contents list now separates name/icon, size, count and proportion, with a small comparison track, consistent spacing, a clearer selected state and local row hover. It is 350 points wide and retains the existing small overlay scroller, search, per-file cleanup selection, file/folder actions and summary-to-real-contents handoff. This is one side list, not a claim that every chart/list workspace is finished.

**App details → Architectures** reads the selected main executable through Swift, on an actor, when requested. It shows the reported CPU slices and logical file sizes. Prior app observations request a current check; malformed/unsupported/unavailable reads have a separate state. This neither verifies app compatibility nor adds any new removal authority. [Reader bounds, signature experiment and required slimming/recovery work](../NATIVE-BINARY-SLIMMING-DESIGN.md).

## UI review

| Before | After | Why |
| --- | --- | --- |
| A fixed-height landing stack always lived in a scroll view | Default content fits without an outer scroller; optional expanded details retain scrolling | Respect the first-opening requirement without hiding features or shrinking text |
| Seven tools were entries in a transient More selection menu | A persistent tools bank with direct navigation and a return action | Keep the tool collection visible while moving between its pages |
| Long tool names did not suit the narrow rail | Short visible labels and complete accessible names/help | Keep every entry readable at the existing stable width |
| Chart-side file rows mixed controls, color dots and repeated text | Aligned icon/name/value rows with secondary metadata and a quiet proportion track | Improve comparison and selection without extra cards around every item |
| Architecture information was absent | A bounded, separate details section | Expose useful app metadata without implying that a binary can safely be modified |

## Verification and limits

The default-landing regression first failed against the previous view's outer scroller, then passed after the layout change. The final full **debug** native run discovered 453 XCTest functions: 452 passed and one existing helper-gated integration case was skipped. All 232 Swift Testing functions passed: **684 successful functions**, no failures. The authored signed-fixture reader case was enabled for this run.

Checks cover all Mach-O table/header byte orders and widths, truncation, overlap, overflow, duplicate/incorrect slice identities, reserved data, alignment, unknown CPUs, bounded header reads for a simulated 4 TiB file, selected metadata mismatch, no-follow aliases, FIFO refusal, changed files/parent edges, cancellation, late-result ownership and owned-descriptor release. These establish specific invariants, not full code validation, arbitrary adversarial filesystem atomicity, a whole-app leak guarantee or a complete security audit.

Forty component captures cover the existing signing/group states, architecture states and a 64-slice list, both landing sizes, both navigation banks and the Browse Contents list, in light/dark. Layout checks use actual AppKit/SwiftUI hosts, native scroller inspection and bitmap OCR of critical labels. No default Storage scroller is present; the seven age rows and bottom detail link are within the captured pane. The tools test checks all visible labels and the complete feature-set mapping. The Contents test retains the existing selection and summary actions. The retained images were visually inspected; hidden/inactive-host rendering is not live key-window control appearance.

A fresh CUA attempt on the then-current isolated QA `0.8.48` /294 returned **`Sky Computer Use native pipe startup failed`**. The new candidate was not launched. Actual pointer/trackpad/key focus, live first-window/titlebar geometry, transition interruption, hover frame pacing and reported chart stalls remain **unverified**. No shell/AppleScript/synthetic-input fallback was used. The existing native map hover and interaction tests pass in the full suite; that is not evidence that the user's lag report is resolved. No FPS, launch-time improvement, whole-app zero-leak, notarization or App Store-readiness claim is made.

No Go/web/API behavior changed in this checkpoint, so their broad suites were not repeated. Packaging still builds and verifies the versioned helper. Binary slimming is not exposed: the authored experiment demonstrates a resource-seal failure for one layout, and the full apply/rollback protocol remains work.

## Next UI work

Keep all features. Continue reviewing chart/list workspaces as complete compositions, shared hover/selection feedback, glyphs and typography as a brand system, and the quality of dense detail surfaces. Measure live chart navigation/hover and cached-versus-fresh reads before attributing stalls or claiming an optimization. The first-opening fit must remain a regression requirement through those changes.

Package hashes, source identity, retained captures and completed owned-artifact cleanup are recorded in [the machine-readable record](native-landing-and-tools.json).

## Package and cleanup

Prepared `0.8.49` /295 and the closed private QA copy pass strict deep signature verification. The previous `0.8.48` /294 candidate and normal `0.8.31` /277 target retain their exact fingerprints and valid signatures. The normal, Preview and installed service PIDs remain observed unchanged. QA identity/environment and its installer bytes are preserved; QA was updated only while closed.

After all owned build/test/package jobs ended, identity-checked build, render and authored-fixture roots were removed: **1,037,643,776 allocated artifact bytes**, about **990 MiB**. This is not a guaranteed physical free-space delta on APFS. Five inspected captures and small evidence logs remain. Another project's compiler activity and unrelated `.agents` / `semantic-review` directories were preserved.
