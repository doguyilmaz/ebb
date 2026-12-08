# Native Homebrew workspace — 0.8.30 /276

Native UI and runtime implementation on `feat/native-workspace`, based on `1a281d2`. The final release suite passed **284 XCTest +183 Swift Testing functions =467**, including 31 new runtime/state/layout functions. Forty nonvisible component renders cover nine workspace states at 900×704 and 1112×704 in light/dark, plus catalog/package reviews. The native list stays at `(0,254,345,359)` through those workspace states. Package identifiers and exact checks are recorded in the accompanying JSON.

## Behavior and scope

**More → Homebrew** and command search open a local native workspace. The user explicitly reads the installed inventory or reviews a catalog refresh. Nothing runs merely by opening the page. The existing scanned project/Bun dependency inventory remains in Insights.

Homebrew JSON v2 supplies installed versions, catalog versions (including formula revisions), package identity and reported update/pin/disable state. The list preserves every returned installed entry, supports name/token/description/version search, and separates update candidates, all installed packages, command-line formulae and casks. Unknown policy fields cannot enable an upgrade. Self-updating apps and `latest` casks do not imply a known comparable installed application version.

The architecture-preferred standard `/opt/homebrew/bin/brew` or `/usr/local/bin/brew` is shown. This is one installation, not a merged inventory of every prefix. Inventory reads suppress automatic catalog refresh; Homebrew may fetch missing metadata. A catalog timestamp means a successful explicit `brew update` in this ebb session, not continuous freshness or an external-update timestamp.

Catalog refresh is reviewed because it updates Homebrew itself, taps and metadata, and Homebrew can migrate renamed or moved packages. Formula update reviews show installed/catalog versions and explain dependency/dependent changes, package scripts, settings/services and lack of Undo. Only the selected eligible formula is named in `brew upgrade --formula <token>`; dependencies/dependents may also change. There is no update-all action. Cask/application upgrades, Sparkle, App Store updates, uninstall, pin editing and custom/dual-prefix management remain open.

## Native operation ownership

- A runtime actor serializes inventory and mutation work. Reviews expire after five minutes, are replaced by a newer review and are consumed once. Execution rechecks the reviewed installation's resolved path/device/inode/size/mtime and the selected package's reported metadata.
- These are preflight checks, not a filesystem lock or an exact version transaction against another Homebrew client. Homebrew retains its own command/installation semantics and locking.
- The C adapter uses `posix_spawn`, literal argv, a new process group, explicit environment, `/` working directory, null stdin and close-on-exec defaults. No user shell command, inherited credentials, `sudo`, or process-name kill is requested by ebb.
- Automatic update, analytics, install cleanup, autoremove and sudo are disabled through explicit Homebrew settings. Conflicting known policy overrides in the system/prefix/user `brew.env` files are refused; alternate user-config redirection is refused. Configuration reads require bounded regular UTF-8 files and reject FIFOs/oversized files.
- Stdout is capped at 8 MiB; stderr is drained concurrently with only its last 64 KiB retained. Command failures expose the trailing 8,192 characters of retained stderr, or an 8 KiB stdout fallback, in the bounded details popover. A continuous writer cannot starve the cancellation check.
- Inventory requests have 120-second budgets, catalog refresh 300 seconds and formula upgrade 1,800 seconds. Stop/timeout signals only the owned process group, escalates after one second and reaps the leader before service reuse. The leader stays unreaped while its group may still be signalled, preventing PID reuse during that window.
- Kernel/filesystem operations and termination of a process stuck in kernel I/O are not hard realtime guarantees. Detached descendants that deliberately leave the group are outside the group guarantee. Other applications and services are not killed by name. Stopping or a nonzero exit cannot roll back completed package changes.
- A completed operation followed by an unreadable inventory is explicitly identified as a follow-up failure. Prior inventory remains readable with a local error; it is not silently presented as a new successful inventory. Cancellation cannot publish a late success.
- Pending reviews retire on navigation/shutdown; an explicitly started operation can continue while browsing. The workspace footer links back to its active operation. Store working-state and reconnect guards prevent overlapping ebb actions. Quit joins cancellation/termination.
- Demo is refused in the production runtime and disabled while status is Demo/unknown in the UI. Root/effective-root execution is refused.

## UI review

| Before | After | Why |
| --- | --- | --- |
| Homebrew attribution without a management flow | Searchable native table and separate inspector | Installed software and update decisions become reachable without mixing them with scanned project caches |
| An absent update could imply current software | Reported state, unknown catalog freshness and explicit session refresh date | A local cached result does not prove the latest available software |
| Stress-fixture package name and description filled the inspector | Two-line selectable title, full-name help and optional full description | Versions and the update decision stay reachable while full detail is retained |
| Progress/error content could displace the list | Reserved status strip, fixed inspector action area and bounded diagnostic popover | Read, stop and failure states keep list geometry stationary |
| One busy state could hide ongoing local work on another page | Active-operation link in the existing footer | Browsing does not lose the route back to Stop |

AppKit supplies virtualized rows, keyboard selection, system fonts, overlay scrollers and normal focus handling. Search/filter updates do not animate. The inspector scrolls independently; the action footer remains outside its scroller. Reviews retain full long version text in a bounded native scroller.

## Validation boundaries

Only owned temporary script/data fixtures execute Homebrew-shaped operations in this wave. **No real host `brew info`, `brew update`, `brew upgrade`, uninstall, cleanup or service command was run.** Service tests inject responses; separate process tests execute owned scripts and system printf/shell/sleep fixtures. This proves command construction, policy/state ownership and the native process adapter, not a successful real-world formula upgrade or every Homebrew release/tap.

The UI tests render nonvisible AppKit/SwiftUI hosts. They are not live pointer, keyboard, window-sheet, trackpad or performance measurements. Live CUA remains unavailable: `Sky Computer Use native pipe startup failed`; browser access host is unavailable. Return/Escape are declared with SwiftUI keyboard shortcuts; their live behavior remains unverified.

Initial development failures were corrected before final verification: the new section needed an exhaustive page-loader case; a 150 ms process deadline could expire before its fixture wrote a readiness file; an offscreen test incorrectly assumed SwiftUI's Return shortcut appears as an `NSButton.keyEquivalent`. These are not reported as discovered vulnerabilities or existing user-app defects.

This is not a complete security audit, lifetime leak proof, App Store readiness claim or reference-feature parity claim. The direct-distribution runtime uses the installed Homebrew code and configured sources under the user's existing account. No third-party reference code/assets were imported.

## Primary references

- [Homebrew JSON interface and compatibility](https://docs.brew.sh/Querying-Brew).
- [Homebrew command and environment documentation](https://docs.brew.sh/Manpage).
- Installed Homebrew source reviewed at `9230f0ee0313f78cde0e16bc33b2ce3ba4d383d6`: `formula.rb`, `cask/cask.rb`, `cmd/update-report.rb`, `cmd/update_report/reporter.rb`, `cmd/update_report/reporter_hub.rb`, `bin/brew`. Source inspection informed behavior; no Homebrew source was copied into ebb.

See [machine-readable evidence](native-homebrew-workspace.json) for final test totals, retained renders, exact package hashes, checks and owned cleanup bytes.

## Final package and cleanup

The 0.8.30 /276 candidate and closed isolated QA copy passed strict deep signature verification. Exact-package native integration, engine handoff and Demo service-review probes passed. The installed ebb app/service, running comparison Preview and private installer fixture were preserved. No real host Homebrew operation ran.

Completed SwiftPM products and the two temporary render directories were removed after every owned job ended: **553.28 MiB allocated**. The candidate, isolated QA, nine selected renders and small logs remain. Disk-wide free-space movement is not attributed wholly to this cleanup.
