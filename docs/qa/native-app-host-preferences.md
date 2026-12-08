# Host-specific app preferences

Source `0f94107` addresses the ByHost discovery gap recorded in [the reference coverage review](native-app-reference-coverage.md). It does not establish complete Pearcleaner/Mole parity, reproduce the owner's particular leftover service plist, or complete the wider redesign/security review. No reference program was executed or copied into ebb.

## Behavior and boundaries

Both saved-scan inventory and selected-app discovery now recognize `Library/Preferences/ByHost` as a distinct location. The filename is split into application domain and host suffix before matching. This avoids treating the host as part of the app identifier; similarly prefixed neighboring identifiers do not match. Shared claims use the most specific configured location, so the enclosing Preferences location cannot mask ByHost ownership checks.

The recognized suffix formats are UUID-shaped, legacy 12 hexadecimal digits and `UnknownHostID`, following [Apple's published Core Foundation implementation](https://github.com/apple-oss-distributions/CF/blob/main/CFPreferences.c). This historical source describes filename conventions; it is not a claim that every current macOS preference uses these formats or belongs to this physical Mac. An unfamiliar suffix with a matching domain appears as an uncertain, kept candidate in live inspection. Saved inventory admits only recognized, scanned regular files because it lacks that uncertain-candidate presentation.

Directory enumeration stays home-root bounded and entry limited. Matching directories, links, escaped parents and unavailable files do not become removable preference files. Duplicate application identifiers and overlapping helper domains retain shared-use protection. Catalogue completeness, exact measured selection and revalidation remain required. Neither the ByHost directory nor its Preferences parent gains removal authority.

Native Apps explains the relationship as **Host-specific preferences**, including that settings may come from another Mac. A relationship label is explanatory only; it cannot make a kept/shared/uncertain location selectable. The existing Preferences category and API relation value remain compatible.

## Validation

- Go packages `internal/apps`, `internal/app`, `internal/clean` and `internal/walk`: **309 top-level test functions passed**, two conditional tests skipped. Nested table cases are not counted as additional test functions. The skips are the explicitly gated native absent-app probe and `EBB_NATIVE_BENCH_ROOT` comparison.
- New cases cover canonical/legacy/unknown suffixes, two-label identifiers, neighboring identifiers, helper claims, duplicate installations, malformed names, matching directories, leaf/parent links, saved-scan scope, new discovery invalidation and changed measured content.
- Exact file selection succeeds while the parent folders, shared file, uncertain file and an unmeasured matching path are rejected. No removal was executed.
- Native focused filter `AppInspection|AppFileInventory|AppFilesOutline`: **31 XCTest functions passed**, no failures or skips; Swift Testing selected no functions. This is not a fresh full native-suite result.
- Ten mounted evidence-popover renders cover five relationship presentations in two appearances. The long ByHost title truncates in the heading while its full path remains readable below. Width is 400 points and height remains within the existing 450-point bound. [Light](images/apps318-host-preferences-light.png) and [dark](images/apps318-host-preferences-dark.png) examples are retained.

The initial 8,192-claim ByHost matching microbenchmark exposed repeated suffix parsing. Parsing once per candidate reduced the local three-sample range from 2.560–3.002 ms/op to 0.440–0.511 ms/op, with 1,664 B/op and 36 allocations unchanged. This is a narrowly measured matching routine, not whole-app speed, frame rate or leak evidence.

These are ordinary authorized development tests using authored fixtures and a source-traced boundary review, not certification of a complete security-audit execution environment. No user files, shared/system service definitions, Homebrew packages or installed daemon were changed.

## Delivery status

Prepared comparison **0.8.65 / 311** is available at `dist/native-refined/Prepared/0.8.65-311/ebb Refined.app`. [Machine-readable evidence](native-app-host-preferences.json) records source, executable hashes, signatures, test counts and preservation checks. The private QA copy retains its own bundle identity/environment and is re-signed; its helper is byte-identical to the candidate.

Live native QA used two authored app bundles and five preference files in the existing private fixture home. Selecting the test app found its bundle, two eligible preference files, one shared helper preference and one uncertain-host preference. The similarly prefixed neighbor was absent. Both kept reasons and the new relationship explanation were visible. The final review contained only the two explicitly retained preference selections (8 KB); it excluded the app, both parent directories and kept files. Discard and Check again preserved the two-file selection. Selections were cleared before quitting; no removal was attempted.

Nine authored fixture files, the earlier PNG/PDF fixtures and installer remained byte-identical. Comparisons 308–311 and normal 277 passed signature/fingerprint checks. The private app and port 47438 were closed; the normal target and installed daemon were not replaced/restarted. Finished owned release/render outputs totaling 109,539,328 allocated bytes were removed. Reusable debug outputs remain for the ongoing redesign tests after available disk recovered above 11 GiB; existing `.app` comparisons remain intact.

The live popover can scroll its full location on a constrained window; the short explanation and kept state remain visible. Mounted renders and this interaction check do not establish physical trackpad smoothness or aesthetic acceptance of the entire Apps workspace.

Still open: nonmatching LaunchAgent program-path associations, privileged/shared helper review, vendor/nested data, receipts, plugins/Steam, multi-app removal and reference parity. Product-wide visual composition, branding, remaining duplicate functions, cloud/external storage and measured physical smoothness remain required. This narrow feature is not a substitute for the user's stronger redesign request.
