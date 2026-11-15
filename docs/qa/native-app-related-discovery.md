# Live related-file discovery for app inspection

Unshipped backend work after `ee34a61` on `feat/native-workspace`, in the existing checkout. The prepared app remains **0.8.34 /280**; no new UI, API endpoint, package or installed-service change is included. This connects live app metadata to related-file candidates, independently of a published disk scan. It does not yet connect those candidates to measured private contexts, deletion plans or the native Apps screen.

## Implemented

`apps.DiscoverRelated` requires an owned, unchanged catalogue and bundle read. A chosen parent alias/firmlink spelling can represent the same catalogued directory and descriptor-read metadata; the chosen path is also independently revalidated. Home aliases are supported and their resolved identity is bound. Redirecting an app/home alias, replacing home with the same-looking candidate names, changing the catalogue or editing public authority fields invalidates the evidence. JSON-decoded/zero values have no private proof.

Discovery streams immediate entries of the existing 12 Library matching places through the native bounded-directory visitor. It reuses exact identifier/name/suffix matching and documented Chrome stable/VS Code stable defaults. It never descends a matching data subtree, opens its files, invents a byte measurement, starts a subprocess or publishes/replaces a disk snapshot. It does re-read selected/catalogued app metadata to validate those identities.

`RelatedLocation` distinguishes identifier, name and documented-default relationships. Name matching is a candidate relationship, **not exclusive ownership**. Other installed copies with the same bundle identifier, another app's identifier/name match, and overlapping documented parent/child claims mark data shared. Group containers and documented shared locations remain shared regardless of another visible claimant. An incomplete catalogue marks locations **uncertain**, separately from positively found shared matches, and records why they must be kept pending separate review. Catalogue completeness still covers only its requested roots, not every installed app on the Mac.

The default map remains intentionally exact: stable Chrome nested data is not a vendor-wide prefix; stable VS Code does not gain Insiders/lookalike defaults. `.vscode` contributes its immediate regular-file/folder children, preserving the protected top-level folder. Shared editor data is kept. Candidate leaf links/special files, outside-home Library escapes, undownloaded metadata and unreadable matching locations are not followed/offered as inspected targets. Incomplete/changed locations remain explicit issues.

Bounds: 32,768 enumerated entries across matching places/defaults; 512 retained candidates; 1 MiB of retained target-path bytes; 4 KiB per target path; 128 issues. Existing catalogue limits and four metadata workers also apply. Cancellation is checked during streamed enumeration, collision checks and revalidation. Ordinary filesystem calls are not promised to be interruptible mid-call.

The private candidate fingerprint binds candidate paths, relationship/keep flags and requested-place completeness. It deliberately **does not bind data content or file size**: changing content at an existing matching path can keep candidate membership valid. A separate measured target/provenance context must perform that work before plan creation and execution. Discovery proof alone is never deletion authority or evidence that a whole subtree was scanned.

## Verification

The final full Go suite/vet, focused apps/walk/clean race run, ten new regression functions and completed-artifact cleanup are in [the JSON record](native-app-related-discovery.json). Fixtures cover matching specificity, duplicate app IDs, parent/child collisions in both directions, group/shared data, stable documented defaults, lookalikes, partial catalogue versus known sharing, candidate additions/removals, unrelated siblings versus content changes, private/JSON boundaries, replaced home, chosen/home aliases and redirects, outside Library links, candidate/issue bounds and cancellation. No real user app data was removed or measured.

An isolated matcher benchmark checks one synthetic path against 8,192 unrelated claimers. It excludes catalogue/directory I/O, subtree measurement, API/plan execution and UI. Prefix classification occurs once per candidate, rather than rebuilding Library prefixes per claimant. No before/after speedup, real-disk speed, end-to-end performance or FPS claim is made.

| Before | After in this backend output | Why |
| --- | --- | --- |
| Related files depend on a published disk tree | Bounded live relationship candidates | Prepare targeted app maintenance without a full disk scan |
| A name match can look like ownership | Explicit relationship type and separate shared/uncertain state | Keep the later review honest about its evidence |
| Incomplete metadata can look like a known collision | Uncertainty has its own flag and keep explanation | Avoid inventing a confirmed shared owner |
| The selected alias may differ from the catalogue path | Bind real bundle/metadata identity while preserving chosen spelling | Support real chooser/Finder paths without trusting client text |
| Candidate membership can be confused with measured content | No sizes/content authority in candidate output | Require the actual measurement/provenance bridge |

No Swift/web/schema/UI source changed and no fresh native visual QA is claimed. The next work remains per-volume measured contexts, expiry/retained-memory bounds, exact target membership, plan/execute identity/config/protection revalidation, existing approval/work lease/Trash/undo integration, native discovery/intake/inspector states and end-to-end owned-fixture removal/reset/undo plus live UI checks. The existing app cleanup running check uses executable names; the direct-app bridge should verify selected-bundle process ownership with an owned identical-executable-name fixture before enabling that path. Review the Apple-app policy alongside that bridge: downloaded Apple applications need a filesystem-protection distinction from built-in macOS apps; the existing blanket Apple refusal remains unchanged here.

After all owned jobs terminated, **110.13 MiB allocated** of the exclusively created race cache were removed after its recorded directory identity was checked. Fixtures were cleaned by their test owners. Existing normal/Prepared/Preview/QA apps and installed service were preserved; no Swift build or worktree was created.
