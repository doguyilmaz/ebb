# Coherent app observations and icon refresh

Source `3daa6af`, branch `feat/native-workspace`. Candidate `0.8.40` / `286` is prepared separately from the normal running app. Work stays in the existing checkout.

An app replaced at the same path with the same version could retain ebb's old icon request and a ready inspection. A later catalogue could also display newer metadata beside signing/group details captured by an earlier check. Public observation tags now let the native client distinguish these observations, while typed presentation keeps each report's name, version and signing details together.

| Before | After | Why |
| --- | --- | --- |
| Icon requests identified only by path | Live metadata observation participates in the request key | A same-version bundle replacement can request a new icon |
| A full icon cache discarded every entry | Bounded 256-entry LRU evicts one oldest entry | Preserve recently used icons and avoid a complete cache restart |
| Same-path refresh could replace the image with a placeholder | Keep the image while its replacement loads; reject late results | Avoid an unnecessary flash without showing another app's icon |
| New app metadata could accompany old signing/group information | A typed observation carries the complete report; expired/refreshing reports say “Earlier check” | Explain exactly which check supplied the details |
| Only selected-app metadata changes expired a check | Changed catalogue observation expires the context; an already matching fresh check is retained | Another app can change shared-data ownership |

The helper derives bundle metadata tags from the identities it already read for the bundle directory, Contents/Info.plist and Info.plist bytes. It adds no filesystem reads. Catalogue and inspection tags link to the helper's existing private catalogue fingerprint. Public hashes never replace server-owned catalogue, selected-location, configuration, measurement or execution proof. Round-tripping a public bundle cannot mint removal authority.

These are metadata observations, not full executable/resource integrity checks. Changes only to some resources in place may not alter this tag, and NSWorkspace retains its own system icon behavior. Older helpers and sources without tags keep version/path fallbacks. There is no claim that all legacy icons refresh immediately.

## Verification

The full native run passed **604 tests: 374 XCTest and 230 Swift Testing**. Checks cover same-path/same-version atomic replacement, bounded optional transport fields, old-helper decoding, coherent earlier identity details, catalogue catch-up and ownership expiry, out-of-order icon completion, cancellation/lifetime and LRU eviction. Go full tests, vet and the apps/app/clean/server race checks passed. Web typecheck and 80 tests / 274 assertions passed; API types were regenerated and production assets built with version 0.8.40.

Twenty nonvisible native component renders cover ten identity states in light/dark, including unchecked, missing signature, earlier report and 64 groups. The popover stays 450×390 with one small overlay scroll area. Inspected examples: [earlier identity](native-app-observations-previous-light.png), [earlier groups](native-app-observations-groups-dark.png). These hosts do not establish live keyboard/trackpad behavior or perceived smoothness.

For catalogue cost, three alternating baseline/current pairs each ran 100 iterations over 64 warm owned fixture bundles. A Go compilation overlay used baseline `35276a4` without another checkout. Baseline/current median elapsed times were 6.148/5.685 ms; observed ranges overlapped (5.548–6.564 / 5.477–6.014 ms), so this is **not evidence of a speedup**. Median Go allocation bytes increased from 1,091,009 to 1,111,035 (about 1.8%), with 130 additional allocations per catalogue. A preliminary implementation used another 128 allocations; stack hash buffers removed those. This fixture excludes native allocations, cold real-app I/O, HTTP/decode and UI/FPS.

The prepared candidate and updated closed private QA copy passed strict deep signature verification. Its exact helper passed native integration, signed-app inspection/reset/removal/Undo, engine handoff and Demo service-review probes. The signed-app probe also verifies that the API catalogue and report agree on their own observation tags. The normal 0.8.31 /277 target retained its fingerprint and observed PID; Preview and the installed service retained their observed PIDs. QA identity/environment and installer bytes were preserved.

Live CUA again failed with `Sky Computer Use native pipe startup failed`; QA was observed closed afterward. No real user app or host service was modified. After all owned jobs drained, identity-checked build, render, race-cache and benchmark-overlay roots were removed: **1,189,191,680 measured allocated bytes (about 1.11 GiB)**. Measurements were persisted before deletion; Prepared comparisons, private QA, two inspected PNGs and small evidence logs remain. Foreign compiler activity was preserved. Overall free-space movement is not wholly attributable to this cleanup.

[Exact evidence, hashes and limits](native-app-observations.json). No full security-audit, whole-app leak-free, reference-parity or App Store readiness claim is made. Optional background observation and trusted review after a bundle has disappeared remain separate product work.
