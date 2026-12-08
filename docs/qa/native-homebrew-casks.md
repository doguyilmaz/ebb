# Native cask/application updates — 0.8.31 /277

This wave extends the [Homebrew workspace](native-homebrew-workspace.md) from `a19aec2` on `feat/native-workspace`. The release suite passed **294 XCTest +193 Swift Testing =487 functions**, including 20 new runtime/native-monitor/state/layout functions. Sixty nonvisible renders cover the workspace, cask review, inspector and notes. Every cask review state measures **550×594** in light/dark; the workspace list remains `(0,254,345,359)`. The accompanying JSON records exact binaries and cleanup. The overall native-app goal remains open.

## User flow

Homebrew now includes cask update reviews for applications, fonts, plugins and installer packages. Homebrew's own reported `outdated` state determines candidates; an app with its own updater is included when Homebrew reports an update. The install receipt version and Homebrew-reported current app version remain separate. Unversioned, pinned, disabled and unknown-policy entries stay readable with their limitations.

A cask needs complete explicit application targets and a published SHA-256 checksum before it can run here. Missing metadata/checksum is explained in the inspector. No `/Applications` location is guessed from an app name. Custom targets reported by Homebrew are retained. Installer/font/plugin casks with no app bundle are supported without inventing one.

Application icons and short location rows replace a block of paths; the full list can be expanded and each location revealed in Finder. Long descriptions remain expandable. Full package caveats are available in a bounded, selectable notes popover. Nothing runs just by entering the page.

The review shows actual checked app paths and on-disk version metadata. It asks the user to save work and keep those apps closed. A running app disables the update action; **Quit apps** requests normal `NSRunningApplication.terminate()`, allowing the target app to present its normal save/refusal behavior. ebb does not force-quit apps, automatically send quit requests or relaunch them. QA sent no quit request to a host app.

## Runtime boundary

- Cask review preparation now has an owned, cancellable busy phase. Leaving the page cancels that preparation; late results cannot present a sheet. Stopping a preparation says no update started. Execution can continue while browsing, with the existing footer route back to Stop.
- The runtime revalidates the sealed review, Homebrew installation identity and complete selected package metadata. It also rechecks each app's resolved path, directory device/inode and a SHA-256 digest of its bounded regular Info.plist. A changed bundle, version, alias target or missing app that appears requires another review. Filesystem reads remain off MainActor.
- `NSWorkspace` supplies a native running-app snapshot. Matching uses bundle identity, explicit/canonical app path and nested executable paths; similarly named sibling paths do not match. Another running copy with the same bundle ID is treated as related.
- Before starting a cask process, the runtime refuses a related running app. During execution a scoped native monitor listens for will-launch/did-launch notifications. A matching event cancels the owned process group and waits for termination/reaping before reporting the reason. An unrelated launch does not cancel it. Observers are retired on completion, failure and cancellation.
- The command is a single named `brew upgrade --cask --no-quit --require-sha <token>`, with the previous explicit environment/timeout/output/cleanup policies and `HOMEBREW_NO_UPGRADE_QUIT_CASKS=1`. Conflicting environment-file overrides are refused. There is no `--greedy`, force, overwrite, zap, privilege escalation or bulk update request.
- Homebrew may install dependencies and execute package installer, script or service steps. Its normal quit directive is disabled; other package directives (including signals), trusted scripts and service steps are not represented as incapable of affecting processes. A published archive checksum is not a guarantee about all package behavior.
- Native launch detection is a response mechanism, **not an atomic lock against another process launching**. A launch can race with a file move; an already-completed change cannot be undone by cancellation. NSWorkspace is not a complete inventory of every headless BSD process or launchd service. Other users/clients, detached descendants, kernel/filesystem delays and full rollback are outside the guarantee.
- Nonzero/stopped operations preserve the prior readable inventory with a clear status and bounded details. Successful commands followed by unreadable inventory remain a distinct follow-up failure. A zero exit does not claim that every application is now current; the returned Homebrew status is shown again.

## UI review

| Before | After | Why |
| --- | --- | --- |
| Cask updates were reference-only | Reviewed named cask update with app locations, running state and native launch guard | App updates become an actionable native workflow |
| Self-updating apps were always excluded from the Updates filter | Included when Homebrew actually reports `outdated` | Preserve Homebrew's observed result without guessing from receipt-version inequality |
| Showing the Quit button enlarged the new sheet by 7 points | A reserved header height keeps closed/running/missing/Demo/busy review size equal | The user's action does not move when app state changes |
| A fixed 64-point version area wasted space on short versions | Short versions use 24 points; long versions keep a 64-point native scroller | Readable review with less empty space and full version access |
| Application paths were a text block with a generic glyph | Native app icons, location rows, reveal actions and expandable full list | Easier recognition and navigation without losing data |
| New modal scrollers inherited default sizing | Shared small overlay scroller configuration with reserved text gutters | Match the existing native workspace and keep scrollbars off content |
| A launch-triggered stop was only explained in Details | The status line names the opened app and the stop reason | The user can understand why work stopped immediately |

UI checks use nonvisible AppKit/SwiftUI hosts. Cask reviews cover closed/running/missing/Demo/busy states with eight long paths; inspector and long package notes are rendered separately. Native UI geometry and small overlay scroller properties are checked. These are not live pointer/keyboard, save-dialog, window-sheet or trackpad checks.

## Evidence and limits

Service fixtures cover literal named argv, published-checksum/location policy, self-updater status, installer/font/plugin artifacts, bundle-version/digest changes, aliases, missing targets, running bundle IDs, nested helpers and malformed/oversized/FIFO plists. Controlled native-monitor callbacks cover initial refusal, unrelated events, error/cancel ownership and observer lifetime. A matching callback cancels an **owned temporary shell/sleep fixture**, and its leader is verified reaped. It does not prove live macOS notification delivery for an arbitrary installed app.

No real host `brew info`, update, upgrade, uninstall, cleanup, installer, service or user-app quit was run. All filesystem changes are in owned temporary fixtures; host Homebrew code was only inspected. No external app code/assets were copied. Live CUA remains unavailable: `Sky Computer Use native pipe startup failed`; `The browser access host is unavailable`.

Development notes: MainActor annotation was made explicit for the native snapshot closure; a test needed its Foundation import. An initial guard fixture used a four-second readiness window while concurrent render suites deliberately occupied MainActor; it now observes a complete PID off that actor with a separate bounded external-process budget. This is not reported as a product failure. Icon recycling was corrected during implementation to clear rather than permanently detach a reusable icon view, with a regression fixture.

Remaining work includes checksum-free/unknown-location compatibility, custom/dual prefixes, app uninstall/pin controls, integrated Apps-page discovery, Sparkle/App Store orchestration and real-host update/quit validation. The existing path-keyed icon cache may retain an earlier icon until eviction/session end. No whole-app lifetime leak, full security audit, FPS/startup, App Store readiness or reference-parity claim is made.

Primary behavior references: [Homebrew command/environment documentation](https://docs.brew.sh/Manpage), [JSON interface](https://docs.brew.sh/Querying-Brew), and installed Homebrew commit `9230f0ee0313f78cde0e16bc33b2ce3ba4d383d6` (`cask/cask.rb`, `artifact/relocated.rb`, `artifact/abstract_uninstall.rb`, `cask/upgrade.rb`, `cask/installer.rb`). Source review confirmed that `--no-quit` skips a quit directive rather than locking application execution, and that installed cask configuration supplies explicit target locations.

## Packaging preflight

The candidate was observed running after packaging. It was not quit, restarted or rewritten. The closed isolated QA copy was updated from read-only candidate files, with before/after source hashes and strict signatures checked. A former QA-copy guard unnecessarily refused an active read-only source; only the destination now needs to be closed.

The packager now refuses an observed live desktop/helper target before building and rechecks before bundle writes. A live-target refusal probe verified unchanged desktop/helper/plist hashes and no build start; process-inventory failure also stops packaging. This is a preflight guard, not an atomic lock against a new launch between checks. Full staged/atomic bundle replacement remains a packaging improvement to pursue. The guard script changed after the final binaries were built; embedded desktop/helper sources did not.

## Final package and cleanup

The 0.8.31 /277 candidate and updated closed QA copy passed strict deep signature verification. Exact-package native integration, handoff and Demo service-review probes passed. The running candidate was preserved without restart; its source binaries stayed unchanged during the QA copy and packaging-refusal probes.

After all owned jobs ended, **560.1 MiB allocated** of SwiftPM products and temporary component renders were removed. Nine selected images, the candidate/QA bundles and small evidence logs remain. Disk-wide free-space change is not wholly attributed to this cleanup.

[Machine-readable checks, hashes and limits](native-homebrew-casks.json).

The observed running process was not started later than the candidate's final signing timestamp. Its in-memory build is therefore **not verified as this new candidate**. No restart was forced; exact version/hash/signature claims concern the on-disk bundles.
