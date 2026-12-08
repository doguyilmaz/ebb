# Background helpers and the apps they reference

Version 0.8.678, build 924. Open Background helpers → Review. A helper that mentions several apps now appears there even when its program is present and none of its individual bundle identifiers has several possible installations. The inspector expands the observed references. Pause and Resume explain the account-wide effect and list the app names found in the last inventory. An identifier that resolves to several possible copies retains its own explanation.

In the confirmation sheet, the configuration path comes before the program that was verified for the operation. Both share a single scrolling area with the reference list. The action, its consequences and the controls remain visible outside the scrolling area. Long paths remain selectable in full.

## Selection and verification

- The workspace uses the exact UTF-8 spelling to select a configuration, restore a table row, retain a check and accept a review. A fixture switches between two visually identical plist names and verifies that the second starts unchecked and cannot execute the first review.
- App references parsed from program arguments also retain their path spelling. Two different spellings survive deduplication and the per-app index. Repeated references to one installation keep the single-app presentation.
- The native service checks that the configuration comes from the expected directory, its current program has the displayed path spelling, and the other LaunchAgent files are checked for conflicting labels. Fixtures exercise a stale program from the inventory and a definition with a different spelling from the actual enumerated configuration.
- The fixture inventories and launch-service adapter run locally. These tests use no real account changes and do not establish that a particular app owns a helper. Simultaneous distinct filenames on a live cloud provider and spoken VoiceOver traversal are open.

[Light appearance](../../dist/native/Comparisons/923-924/several-apps-light.png) · [Dark appearance](../../dist/native/Comparisons/923-924/several-apps-dark.png).

## Candidate verification

208 XCTest cases and 38 Swift Testing cases passed in the initial runtime and affected UI suites. The two opt-in XCTest cases subsequently passed with their required inputs. One used four temporary ad-hoc-signed arm64/universal app fixtures. The other used the signed 924 helper in an isolated image catalogue. In that run, the native Vision path ranked 599 other images in a 600-image catalogue in 4.56 s with Vision warm. Process peak resident memory reached 72.0 MiB. The fixture was removed after owners exited. This is one integration run; sustained memory use and ranking quality on a varied personal library remain open. [Resource sample](../../dist/native/Comparisons/923-924/image-probe.json).

The mounted comparison uses the 923 confirmation view from commit `94823f1` and the candidate view with the same two-app fixture. Light and dark recordings verify the reference names and both path labels. Long-path tests retain the footer and use a single scrolling area. Visually inspecting the renders exposed a missing system symbol; the candidate uses an AppKit-verified symbol. Candidate bundle and helper signatures verified locally. [Compare the sheets](../../dist/native/Comparisons/923-924/helpers.html).
