# Native Apps updates and staged packaging — 0.8.32 /278

This wave starts from `5de8a07` on `feat/native-workspace`, in the same checkout. The full release suite passed **294 XCTest +203 Swift Testing =497 functions**; ten new Swift Testing functions cover the Apps flow, ownership, native table retention and layout. Thirteen separate publisher/script tests passed. The overall native-app goal remains open.

## Apps entry and behavior

Apps now has **Library / Updates** views. Updates lists Homebrew casks that explicitly declare application artifacts, including self-updating apps when Homebrew actually reports an update. Fonts, plugins and command-line packages remain accessible through **Other packages…** and More → Homebrew. The update count is a count of Homebrew entries, not necessarily individual application bundles.

Opening Updates starts no Homebrew command and needs no disk scan. **Read installed versions** explicitly reads Homebrew's available inventory; the status explains that update information may be cached. Homebrew itself may fetch missing metadata. **Check for updates…** presents the shared native review before refreshing the catalog. That review explains possible renamed/moved-package migrations. The existing named, checksum/location-checked application upgrade review and running-app protections remain shared between both entry points.

The Library inspector offers **Review update…** or **Homebrew details…** only when exactly one known package explicitly reports the same normalized app path. It does not infer ownership from similar app names, bundle IDs or resolved aliases. Inventory is not fetched merely to show this link. Existing app intake, export, reset, selected-file removal and detailed package information remain available. A separate **Open App Store** action uses public NSWorkspace handoff; it does not inspect or automate App Store updates.

## UI review

| Before | After | Why |
| --- | --- | --- |
| Application upgrades lived only in the technical Homebrew workspace | A separate Updates view inside Apps, plus exact-path Library links | Ordinary app-maintenance entry without removing the package workspace |
| A scanned Library was the only Apps entry path | Updates opens without a scanned-library API read or disk scan | Checking managed updates does not demand unrelated work |
| The new tab initially recreated the Library table | Library remains mounted, disabled and hidden from accessibility while Updates is visible | Preserve the same native table and reading position through tab changes |
| The first new layout duplicated source/filter information and left a 289-point list | Search, count and filter share one header; source scope sits in one footer; list is 411 points | More visible applications while retaining readable text sizes |
| Progress/error/action changes could consume different vertical space | Reserved 68-point provider/action row and 54-point source footer | Updates stay at the same content coordinates across all checked states |
| Independent entry points could own competing review sheets | A workspace-level shared review host; page/section/reconnect changes retire preparation/review | Avoid late or misplaced confirmation sheets |
| Reconnect could appear available while the native updater owned work | One availability property shared with the command guard | An enabled action corresponds to an executable command |

The final **42 nonvisible AppKit/SwiftUI renders** comprise nine update states × two widths × light/dark, four Library-link views and two check-review views. At 900×704 and 1112×704, the Updates list frame is `(0,238,345,411)` in every checked state: initial, reported updates, long content, empty, preparing, running, failed, Demo and all-managed. Existing Library layout tests also pass. Ten selected images remain beside this record.

These checks inspect native geometry and component output. They do not establish live keyboard focus transfer, pointer/trackpad behavior, system sheet presentation, animation timing or frame rate. Live CUA failed with `Sky Computer Use native pipe startup failed` and `The browser access host is unavailable`. No replacement external UI automation was used.

## Ownership and validation

The Apps browser has independent query, filter, selection and reading-position state from the package browser. A 2,000-entry fixture checks that isolation. Its catalog subscription captures the receiving object weakly, and a focused deallocation fixture passes; that is not a whole-app lifetime leak test. Shared review preparation is cancelled before tab/section/reconnect changes; held-response fixtures check that retired results cannot present a sheet. The hidden Library table is the same instance on return, disabled and accessibility-hidden while inactive. Valid app intake returns to Library without discarding removal choices.

No real host Homebrew read/update/upgrade/uninstall/cleanup, installer, service mutation, App Store open or user-app quit was run. Metadata/operation responses were injected and filesystem writes used owned fixtures. The packaged helper passed native integration, engine-handoff and Demo service-review probes in isolation. Go/API and TypeScript/schema sources did not change: the earlier full 29 Go packages and web 78 tests/241 expectations remain prior evidence; the production web bundle was rebuilt with 0.8.32.

Development notes: a new layout fixture needed its runtime test import. Another fixture exposed a disconnected Apps host starting a library read; the view now requires a connected client before requesting page data. The initial publisher fixtures tried to copy protected flags from a system binary; they now copy bytes and set an executable mode inside their temporary directory. These setup failures were corrected, and all final checks passed; they are not reported as security findings.

## Staged package publication

The packager now writes binaries, plist, icon and signatures into an owned sibling staging directory. It captures the prior destination identity/hashes, verifies the completed staged signature, locks cooperating publishers, refuses observed live destination desktop/helper processes, and rechecks unchanged input/output before publication. Darwin exclusive rename creates a new destination; atomic exchange replaces an existing one. A failed post-publication verification reverses only an unchanged output still identifiable as this publisher's candidate. Earlier build/sign failures leave the prior bundle untouched. A publication refusal retains the stage for inspection.

Thirteen tests use real macOS rename/code-signature operations on owned dummy app bundles, plus a Bash integration fixture with mocked Swift/Go/process inventory. They cover new/existing destinations, changed destination, signature failure, observed desktop/helper, inventory failure, lock contention/FIFO refusal, rollback, build/sign failures, a target that opens during building and prepare-only operation with a busy ordinary target. An already-open file descriptor still reads the original executable bytes after exchange and deletion of the old bundle. No fixture application is launched.

This is atomic filesystem publication, **not an OS-wide lock against a competing app launch**. It cannot prove late-launch/resource compatibility or prevent every same-user mutation between checks. Tests use this machine's macOS/APFS; they do not certify every filesystem or release. Build/signature success is not notarization or distribution readiness.

A real prepare-only build produced **`dist/native-refined/Prepared/0.8.32-278/ebb Refined.app`**. It passed strict deep signature verification and all three exact-helper integration probes. The normal `dist/native-refined/ebb Refined.app` remains **0.8.31 /277**, with its captured directory identity and five file hashes unchanged; PID 94172 remained running. It was not quit or restarted. Its in-memory build remains unverified. The separate closed QA copy was updated to 0.8.32 /278, preserving its identity/environment and installer fixture, then verified without launching it. The installed service and comparison Preview were preserved.

## Remaining work

Sparkle and App Store update orchestration, checksum-free/unknown-location and unversioned cask compatibility, custom/dual prefixes, uninstall/pin controls, path-keyed icon invalidation, broader system maintenance, reference parity and real-host operation validation remain open. Full security review, lifecycle leak freedom, cold startup/FPS, live focus/scroll/sheet behavior and App Store readiness are not claimed.

[Exact hashes, checks, retained images and cleanup](native-app-updates.json).

## Completed-artifact cleanup

After all owned jobs ended, **573.95 MiB allocated** of SwiftPM products and temporary component renders were removed. Ten selected renders, the Prepared278/normal277/closed QA bundles and small logs remain. Disk-wide free-space change is not wholly attributed to this cleanup. No worktree was created.
