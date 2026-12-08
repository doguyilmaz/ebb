# Owned image discovery and incremental directory ages

November 17, 2026. Inventory source `16211f7`; scan-age correction `c48fba2`. Prepared comparison **0.8.142 /388** contains the age correction and the earlier native similarity runtime. Visual-search service/UI integration is still open; this is not a delivered Similar photos screen.

## Candidate inventory

`InspectImageCandidates` makes a private, bounded native inventory without changing the saved disk scan. Ordinary scans and exact-copy inventories retain their existing small-file aggregation. The added inspection-only option retains individual entries even when empty or zero-allocation; merely setting a one-byte threshold would still fold some of those files because the existing threshold measures allocated bytes.

The catalog admits up to 20,000 image-extension observations, including skips, within the walker's 500,000-entry /64-MiB-name budgets and the existing 64-MiB parent-proof budget. Oversized catalogs fail without a truncated success result. Image paths are bounded; root/parent provenance and fresh regular-file stamps are checked before publication. Revalidation accepts only paths retained by the live owner. Returned slices/stamps are copied; serialized data cannot recreate provenance. The owner retains no tree, file descriptors or image bytes.

Shared/hardlinked files can be visually compared without making a reclaimable-size assertion. Empty, oversized, linked/special, unavailable and changed paths have explicit skip reasons. App packages, libraries, hidden/dependency and synced subtrees remain excluded under the existing policy. Incomplete directory and read-problem counts remain part of the result. An extension identifies a **candidate**, not a validated image; the Swift decoder subsequently checks actual format, dimensions and frame count.

The catalog is not constrained to one Vision batch. A fixture with 617 candidates and more than 512 MiB of logical content is retained through metadata-only reads. Content work still needs the native analyzer's separate count/byte bounds. The service/search owner must partition work and preserve source identity, progress, cancellation and honest completion across batches. No HTTP route, native navigation or deletion control is added by this catalog checkpoint.

## A real correctness issue found during validation

The initial all-package run failed an immediate-scan test because native delivery used the already-supported full-scan fallback while the test required incrementality. The immediate mutation/reload tests now require fresh correct results through either legitimate path; the separate real-journal test still requires an advancing native cursor and an incremental result. No production wait, fallback or deadline was relaxed.

Comparing every reachable node, rather than only file/byte totals, then revealed an actual defect: removing a newest file could leave stale directory `OwnMtime`/`MaxMtime` values in an incremental tree. A deterministic fixture sets the file to Unix time 1,900,000,000, removes it, and sets its directory to 1,800,000,000. Before the fix, both native and generic readers retained the old maximum at the root; a fresh scan reported 1,800,000,000. The regression failed in both readers before the correction and passes afterward.

Refreshed directories now supply their own observed timestamp (from the already-open descriptor on the native path), reset the removed files' own-age contribution, and recompute affected subtree maxima from children to parents after refill. Unchanged branches remain untouched. The synthetic root keeps its existing zero-directory-time convention. Size accounting, file mutation and cleanup authority are unchanged. The new native `fstat` is limited to refreshed non-root directories, not every directory of a full scan.

## Verification

- Eight new inventory/retention test functions cover small and hardlinked images, owned copied metadata, invalid JSON ownership, exclusions/skips, the 20,001-observation rejection, catalogs larger than one analyzer batch, changed files/roots/ancestors, and cancellation before/after admission. Native and generic retention checks preserve ordinary scan aggregation and reject insufficient entry budgets.
- The deterministic age regression verifies both readers. Immediate mutation/reload comparisons now inspect every reachable node by exact path, normalizing only arena IDs; deletion is compared to an additional full scan too.
- Full race suites pass for `internal/tree`, `internal/walk`, `internal/dupes` and `internal/app`. All **30 Go packages with tests pass** in the final all-package run.
- Four selected scan/journal/fallback functions pass **10 serial repetitions**. One earlier run performed concurrently with the full race suites observed the strict native-journal test falling back to a full scan and failed its incremental requirement. That attempt remains a recorded failure, not a clean run or proof of a new production defect. The serial repetitions and final suite pass; broader native delivery under contention remains a performance/reliability gate.
- Release build and strict app/helper signatures pass. The packaged helper's owned sandbox test performs a real incremental scan after deletion, verifies all three directory maxima equal 1,800,000,000, and compares them to an explicit full scan. The test changes only its own temporary fixture and closes its helper afterward. No GUI/frame-pacing acceptance is claimed.

## Metadata discovery measurements

Apple M2 Pro; Go 1.26.11, darwin/arm64. Three measured iterations per case, warm owned 32×24 PNG fixtures in albums of 32 files. This final measurement ran after the test jobs settled. It includes enumeration, provenance checks and catalog construction, but excludes image decoding/Vision and UI. These are arithmetic benchmark means, not latency percentiles or a cold-library result.

| Candidate count | Time/op | Allocated bytes/op | Allocation count/op | Retained estimate |
| ---: | ---: | ---: | ---: | ---: |
| 64 | 22.67 ms | 6,022,474 | 40,478 | 49,415 B |
| 256 | 81.18 ms | 19,264,285 | 157,552 | 188,508 B |
| 2,048 | 629.57 ms | 123,594,352 | 1,249,452 | 1,552,393 B |

`retained-B` is the owner's conservative cache-admission estimate, not RSS. `B/op` includes transient Go allocations; neither measures peak live process memory. The repeated native ancestry checks are a remaining optimization target, but any batching/caching must preserve original parent identity checks. No speedup or whole-app leak claim is made. [Machine-readable evidence](native-image-candidates.json).

## Artifacts and remaining work

Prepared app: `dist/native-refined/Prepared/0.8.142-388/ebb Refined.app`. All **114 earlier comparison apps /570 tracked files** retained their hashes; including388,575 files were checked. The completed owned Go cache was checked for open users and removed; exact cleanup accounting is in the JSON evidence. The one reusable Swift scratch remains `/private/tmp/ebb-preferences-387-build`.

Next: expose source-bound cancellable catalog jobs, partition runtime analysis across catalogs, and build the native visual comparison flow with stable geometry and truthful partial/error states. Real-provider admission, larger/cold libraries, photo-corpus accuracy, PDF similarity and live UI/frame pacing remain open. The [delivery contract](../NATIVE-IMAGE-SIMILARITY.md) and all seven parent workstreams remain active.
