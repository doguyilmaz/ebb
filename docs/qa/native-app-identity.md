# Native app identity and declared shared groups — 0.8.37 /283

Source commit `7bbc59e` adds selected-app signing metadata, declared group discovery and a native details popover. This continues the product goal; full reference parity and live interaction remain open.

## Behavior

The live app inspector has a stable **App details** action. A fixed 450×390 popover separates **Details** from **Shared groups**. The overview leads with signing information, then the bundle ID and exact location; full text remains selectable. The shared-group tab retains every returned group in a small native scroller. A short, always-visible footer explains the scope. Reading a signature is never presented as proof that an app is safe, fully intact, notarized or from a verified publisher.

The helper reads the selected executable’s signing metadata through public Security.framework APIs. It explicitly runs `SecStaticCodeCheckValidity` with `kSecCSBasicValidateOnly | kSecCSNoNetworkAccess` before requesting signing information, because the information getter can perform implicit CodeDirectory validation. Executable pages and bundle resources are deliberately excluded from that metadata-only check. The recorded identifier, team/certificate summary where reported, code hash, local-signature marker and app groups are available. A missing/unsigned/unsupported result has a distinct honest state.

Declared group identifiers can differ from the app’s bundle ID. Existing exact matching Group Containers and Application Scripts locations are now discovered for those identifiers too. Paths are confined to the chosen home; no container-creation API, app launch, shell metadata parser or directory-creation request is used. A declaration proves a relationship only: every such group stays shared, kept, unmeasured for removal and excluded from a removal selection. The existing Apple-data, protected-bundle, catalogue completeness and fresh measurement policies remain.

Signing metadata is read for the selected inspection, not every app in the live catalogue. The related-file fingerprint includes its recorded metadata, so a later signature/group change retires the prior inspection. Public report copies clone the group slice; changing a returned report cannot alter private review authority. Main-executable and bundle metadata identity are checked around the read. FIFO, special, linked, offline and over-budget main executables are not handed to the signing reader. Main executables have a 512 MiB file-size ceiling; that does not mean their pages are fully read or verified. Scalar/output/group limits bound the retained result, not all internal allocations or blocking time inside Apple’s APIs.

The native call is synchronous on the background inspection owner; cancellation is observed before and after it and cannot preempt an in-flight Security.framework call. This is not an atomic lock against external writers. The top-level signature selected by macOS is inspected; exhaustive nested-extension/other-architecture entitlement discovery, full integrity validation, online revocation/notarization assessment and exclusive shared-data ownership remain separate work. No full security-audit or whole-app leak claim is made.

## UI review

| Before | After | Why |
| --- | --- | --- |
| Identity and shared-group data were absent from the live inspector | App details exposes selected signing metadata and all reported groups | Useful information becomes available without a separate command or global scan |
| Bundle-ID naming could miss a declared group with a different identifier | Exact declared group names are matched in Group Containers and Application Scripts | Broader relationship coverage without guessing a vendor prefix |
| A long details column buried group information and its scope note below the fold | Two short native sections and a fixed scope footer | Keep the main decision and its limits readable |
| The first segmented picker repeated its accessibility label visibly | The picker keeps its accessibility label and hides the redundant visual label | Remove repeated text while retaining an accessible control |
| The kept-files popover still used a regular-size scroller | Shared small overlay scroll view; long failure details use it too | Fix a reproduced remaining large-scrollbar inconsistency |
| Changing app selection could retain an open auxiliary popover | Identity/kept popovers close on path change | Retire the previous app’s presentation context |

## Verification

The final native suite passed **337 XCTest +220 Swift Testing =557 functions**. A focused final pass covered 12 XCTest and two native layout functions. The Go suite passed all 29 tested packages; `go vet ./...` passed. Race-enabled apps/app/clean/server packages passed. Generated API types were refreshed; web typecheck and 80 tests /274 assertions passed. The first full Go pass identified the expected stale generated type file; it passed after generation.

Owned ad-hoc signed fixtures exercise the actual native APIs, unrelated declared group names in both Library locations, read-only missing-container behavior, data remaining kept/unmeasured, selection refusal, changed-signature retirement and deep-copy report isolation. Unsigned, malformed, executable-alias and FIFO fixtures have distinct non-success states. Group parsing rejects path syntax and reports truncation. Native interop development corrected an Objective-C numeric boolean and the API’s successful unsigned-information result; these implementation issues are not reported as vulnerabilities in earlier releases.

The retained component renders cover nil, unsigned, unavailable, local, certificate-style, long metadata and 64-group states in light/dark, plus live ready/refreshing/error workspaces. Certificate names in the UI fixture are synthetic, not a claim of real publisher validation. The regular kept-files scroller failed its size assertion before the fix and passed afterward. These are nonvisible AppKit/SwiftUI hosts, not live pointer, focus, sheet, trackpad or keyboard-menu QA.

Three ten-iteration warm owned-fixture measurements of `readAppSignature` took **0.603–0.736 ms/op**, with **31,080 Go-allocated bytes /358 Go allocations per operation** on this M2 Pro. This includes the surrounding bundle metadata rechecks. It does not measure native peak memory, whole-app leaks, real-app cold I/O, startup, FPS or an end-to-end speedup. No real user app was launched, quit, signed or modified by these fixtures.

## References

Public [signing-information API](https://developer.apple.com/documentation/security/seccodecopysigninginformation(_:_:_:)), [app-group entitlement](https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.security.application-groups) and local Xcode 26.6.0 SDK headers were checked. Apple’s [information-wrapper source](https://github.com/apple-oss-distributions/Security/blob/main/OSX/libsecurity_codesigning/lib/SecCode.cpp), [static wrapper](https://github.com/apple-oss-distributions/Security/blob/main/OSX/libsecurity_codesigning/lib/SecStaticCode.cpp) and [metadata/validation implementation](https://github.com/apple-oss-distributions/Security/blob/main/OSX/libsecurity_codesigning/lib/StaticCode.cpp) clarified unsigned results, implicit validation and no-network policy lifetime. No external implementation or asset was imported.

## Packaged workflow

The exact 0.8.37 /283 helper passed the extended owned-app inspection probe: declared native signature metadata reaches the local API, differently named Group Containers/Application Scripts stay kept and unmeasured, a shared-group plan is refused, and a changed signature retires an existing data-only approval. Data-only reset, app removal, exact-byte Undo and no-global-scan behavior still pass; shared group bytes survive removal.

The probe now cleans an identity-checked temporary root even if setup fails, while retaining it if its owned helper has not exited. During fixture development, copying system file flags was refused and a payload in a code-designated bundle location could not be signed. The probe copies only executable bytes and uses Resources for its data payload. Those setup failures are not product defects; their temporary roots were removed after owner checks. Test signing uses only ad-hoc temporary copies; no user application is signed, run or modified.

Binary sources were frozen at `7bbc59e`; `a8664da` only refines the external probe and its cleanup. The normal app remains 0.8.31 /277 and is not restarted. Exact signatures, hashes, probe status and completed owned-artifact cleanup are recorded in the accompanying JSON.

## Final package and cleanup

The prepared candidate and closed isolated QA copy passed strict deep signature verification. Native integration, extended signed-app lifecycle, handoff and Demo service-review probes passed against the exact packaged helper. QA identity, environment and installer bytes were preserved; the normal target fingerprint and observed PID stayed unchanged, alongside Preview and the installed service.

A fresh native UI attempt again returned `Sky Computer Use native pipe startup failed`; the isolated QA app remained closed. Live UI verification remains open.

After all owned jobs drained, the identity-checked Swift build tree, dedicated race cache and 28 temporary renders were removed: **1,133,314,048 allocated artifact bytes (about 1.06 GiB)**. Measurements were persisted before deleting each root. Three inspected images, prepared comparison builds, the closed QA copy and small logs remain. Foreign compiler activity was left untouched. Overall disk free-space movement is not wholly attributable to this cleanup.

[Machine-readable results, exact hashes and limits](native-app-identity.json).
