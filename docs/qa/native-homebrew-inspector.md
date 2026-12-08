# Homebrew package inspector

November 17, 2026. Source `7e742f1`, prepared **0.8.140 /386**. This is a focused package-detail presentation change; all seven parent workstreams remain open.

## Behavior

Installed and catalog versions now share one equal-column panel before the description. A cask's reported app version stays separately identified within that panel. Missing values remain explicit; the view does not infer that an update is safe or available. Long version values wrap rather than overflow horizontally.

Dependencies have a count and an adaptive grid. Up to six appear immediately; Show all/Show fewer exposes longer lists using the existing reduced-motion-aware disclosure. The disclosure resets when the dependency list or selected package changes. Package notes and expanded descriptions also reset on package identity changes.

Manage and Review update stay outside the scrolling content. Review update uses the existing primary button style. The existing upgrade, removal, pinning, checksum, installer/script and self-updater policies are unchanged. This pass does not execute Homebrew or relax runtime guards.

## Verification

The focused `--filter Brew` run passes **48 XCTest +26 Swift Testing functions**, zero failures, using Xcode 26.6.0 and the owned scratch directory. Existing runtime cancellation, stale review, validation, management, cask and state coverage ran alongside layout checks. No real package was updated or removed.

The two new tests cover four standalone version-panel states (450/700 pt, light/dark), plus eight inspector states (554/766 pt, light/dark, ordinary/long metadata). They check visible text bounds, version-label alignment, side-by-side values, document width, and action labels outside the scroll viewport. Ordinary formula details fit without scrolling. Existing page tests also retain the native list frame across inventory/operation/failure states. These are geometry/render checks, not a frame-pacing benchmark.

The first test draft incorrectly selected the first sorted item, a self-updating cask, while expecting a formula update button and different version numbers. Selecting the formula explicitly corrected that fixture error. Vision also missed visible digits and misread Manage in full-page recognition; focused text-region recognition corrected those OCR limitations. Numeric glyph ink bounds have a two-point tolerance because they are not typographic baseline measurements. No production layout was changed to satisfy those OCR errors.

Generated AppKit renders were visually inspected. Representative final renders:

![Narrow light inspector](native-homebrew-inspector-light.png)

![Wide dark inspector](native-homebrew-inspector-dark.png)

The isolated Swift 6 interaction fixture compiled and passed strict signature verification. Its inventory now contains 24 owned fake dependencies to exercise disclosure. The builder accepts validated three-part version and integer build arguments. Production release packaging and strict app/helper signature verification pass; the Go linker reported its existing duplicate `-lobjc` warning.

## Live acceptance remains open

CUA launched the final isolated fixture and captured the empty Homebrew state. Accessibility Read inventory clicks did not change inventory; initial Tab presses changed focus, but later input and Command-Q did not reliably act. A coordinate attempt reported that the app had changed and requested a fresh state; rebinding still showed the initial state. This does **not** establish a production Homebrew defect or successful interaction acceptance. The inert owned fixture process was stopped after this attempt.

Still required for this checkpoint: live dependency expansion/collapse, selection reset, review/Escape, and scrolling with the fixed footer in a reliably interactive foreground window. The earlier [Homebrew live acceptance](native-homebrew-live.md) covers the unchanged operation state flow, not this new disclosure. Physical frame pacing, VoiceOver, actual host Homebrew integration and larger/cask inventories remain open.

## Artifacts

Comparison application: `dist/native-refined/Prepared/0.8.140-386/ebb Refined.app`.

Retained interaction fixture: `/private/tmp/ebb-brew-inspector-live-386/ebb Homebrew Inspector Final QA.app`. It is an injected debug harness, not the shipping app. No engine connection or real Homebrew command runs there.

The preservation and cleanup record is [native-homebrew-inspector.json](native-homebrew-inspector.json). Older comparison applications remain intact; only completed owned scratch/cache and the superseded intermediate fixture are disposable.

Cleanup reclaimed **1,481,945,088 allocated bytes /13,090 files** from the completed owned build/cache/render roots and superseded fixture. All **112 previous comparison apps /560 tracked files**, plus the new prepared app and retained final QA bundle (**571 total checked files**) retain their hashes. The final QA process was confirmed absent before cleanup.
