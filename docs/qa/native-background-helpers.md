# Native background helpers — 0.8.38 /284

Source `e1c3a39` adds reviewed pause/resume for eligible LaunchAgents in the current regular account. The native app retains LaunchDaemons for inspection and preserves the public Login Items settings handoff. This checkpoint continues the product goal; broader login-item coverage and live host verification remain open.

## Behavior and presentation

The page uses a native reused AppKit list with a separate inspector. App paths and declared associated bundle IDs can supply the related application's name and icon. These are presentation hints, not verified publisher or control authority. Search, scope/review filters, full configuration locations, Finder reveal and context-menu copying remain available. Selection follows the configuration path. Refresh retains the visible anchor when rows move; a changed filter begins at the top. Materialized cells request icons, and teardown retires their callbacks.

A fixed 44-point status area and fixed inspector action footer keep progress and errors from inserting a new panel. Checking, preparing, stopping and mutation stay on this page; navigation can continue while an owned mutation settles. Its status action returns to the page. Refresh, including the keyboard command, cannot retire that active request. Other workspace mutations remain interlocked until its child has drained. Inventory errors retain previous rows. Partial or unreadable inventories say so, including when no rows could be read.

The inspector distinguishes **This session: Loaded by macOS / Not loaded** from **At startup: Allowed / Paused**. Loaded means a registered configuration, not necessarily a running process. Check current status precedes preparation. The review separates a short operation heading, the helper's name, effects and exact selectable paths. Long names do not expand the heading indefinitely. Pause is an explicit destructive action without a Return default. The review explains that some app features can stop and that a cancelled/failed multi-step request can leave an earlier change applied.

| Before | After | Why |
| --- | --- | --- |
| Configurations could only be inspected | Fresh status check and reviewed account-scoped pause/resume | Complete the selected helper's maintenance task without deleting its source |
| Each row hosted SwiftUI content | Reused AppKit text/icon cells | Bound visible row work and retain native selection/scrolling |
| Generic helper names hid the related app | App name/icon where an association is available; service label retained | Make the list recognizable without hiding technical identity |
| Progress and errors competed with the main content | Reserved status area, stable list/inspector and local details | Keep the content frame still during a request |
| A very long app name dominated the confirmation title | Short action heading and a separate two-line name | Preserve a readable decision and reachable actions |
| An empty partial read looked like no configured helpers | Explicit incomplete result and recovery copy | Avoid treating missing evidence as an empty inventory |
| A final source replacement could still produce confirmed success | Revalidate after the final observed-state read | Retire results for a replaced configuration |

## Native control boundaries

The runtime uses fixed `/bin/launchctl` arguments through the existing owned native process runner. Product operations use no shell, sudo, plist deletion, arbitrary command field, system-domain bootout or force-kill request. Its explicit environment omits inherited application tokens. Standard output and diagnostics are bounded and never copied into the user-facing failure message. Each command has a 30-second deadline; cancellation drains the owned child before another operation is accepted.

Controls require the current UID and an Aqua GUI session. System daemons, root/setuid execution, Apple/ebb identifier namespaces and unsupported sources refuse before mutation. Namespace protection is not signature-based publisher verification. Shared LaunchAgents affect this account's override and registration, not other accounts.

Only an immediate plist in the declared LaunchAgents directory is eligible. Parent/source ownership, writable bits, source aliases and the resolved regular file are checked. Reads reject special, offline and over-1-MiB files; descriptor metadata is checked around bounded reads. A five-minute, single-consumption review retains hashes of the complete source and identities, not private argument/environment values. Resume also binds the executable's alias, target identity, mode and ownership. Preparation and execution recheck the selected configuration and observed registration. Source/executable proof and cancellation are checked before each mutating step and again before confirmed completion.

Pause disables startup for the named service and unloads that service if loaded. Resume enables startup and loads the exact selected configuration if absent. macOS decides when its configured work runs. A zero exit alone is insufficient: the observed final loaded/allowed combination must agree. Changes are not automatically rolled back after an uncertain result; the page requires a new check. Configuration files remain untouched.

The installed [launchctl manual](/usr/share/man/man1/launchctl.1) documents the chosen operations and warns that `print` is diagnostic, not an API. No `print` output is parsed. The runtime uses the legacy `list <label>` property-list representation and a strict bounded `print-disabled` parser. The latter has no promised machine-readable API: unrecognized/incomplete output refuses control. The loaded job must match the selected label and effective program/arguments. This does **not** prove exclusive on-disk origin or full environment equality. Source validation is not atomic exclusion of another writer, and unload confirmation is not proof that every descendant has exited. Broader BTM/private Login Items state is not read or edited.

The association lookup uses the public [NSWorkspace application-location API](https://developer.apple.com/documentation/appkit/nsworkspace/urlsforapplications(withbundleidentifier:)); it does not launch the associated app. Inventory's elapsed deadline is cooperative; an in-flight filesystem or Launch Services call cannot be preempted.

## Verification

The final full native suite passed **355 XCTest +227 Swift Testing =582 functions**. New cases cover exact account/service commands; source, alias and executable changes; protected/out-of-scope configurations; mismatched loaded programs; unknown GUI context; strict output/absence parsing; partial failures and captured-output privacy; Demo refusal; cancellation/drain; state and shutdown ownership; refreshed list anchors and filtering; and long/partial/error layouts. A real owned child executable exercises pause/enable/load marker changes through the production native runner. It never invokes host launchctl or the selected fixture's target executable, and verifies unchanged plist and neighboring bytes.

An added fixture failed before final source revalidation: replacing the configuration after the last successful request still published success. The same case and the complete suite pass after the fix. This is a corrected case in the new, unreleased control implementation, not a claim of a published vulnerability.

Thirty-two component renders cover 900/1112-point workspaces, light/dark, loaded/paused/long/error/initial/empty/partial states and both reviews. The list frame remains 345 points wide with fewer than 15 available cells for 120 records; reviews stay within 550×680. These are nonvisible AppKit/SwiftUI hosts. They establish named layout/lifetime invariants, not live pointer/trackpad behavior, sheet focus, animation timing, FPS or whole-app leak freedom.

Inspected examples: [light workspace](native-background-helpers-light.png), [long dark inspector](native-background-helpers-long-dark.png), [partial inventory](native-background-helpers-partial.png), [pause review](native-background-helpers-review-dark.png).

## Package, live access and cleanup

Prepared `dist/native-refined/Prepared/0.8.38-284/ebb Refined.app` and the closed isolated QA copy passed strict deep signature checks. The exact packaged helper passed native integration, signed-app inspection/reset/removal/Undo, handoff and Demo service-review probes. The normal 0.8.31 /277 target's fingerprint and observed PID remained unchanged, alongside Preview and the installed service. QA identity, environment and installer bytes were preserved. Go/web source did not change; their suites were not repeated. Embedded production web assets were rebuilt with the new version.

The live UI attempt returned `Sky Computer Use native pipe startup failed`; QA remained closed. Real host launchctl commands and user helpers were not run or modified in verification. Live control behavior, sheet/keyboard/trackpad interaction and perceived smoothness remain pending.

After owned jobs drained, **954,310,656 allocated artifact bytes (about 910 MiB)** were removed from the identity-checked build and temporary-render roots. Measurements were persisted before deletion, including each root's completion. Four inspected PNGs, small logs, prepared comparison builds and private QA remain. Foreign compiler activity was preserved. Overall free-space change is not wholly attributable to this cleanup.

[Exact hashes, test logs, cleanup and limits](native-background-helpers.json). No complete reference-parity, full security-audit or Mac App Store readiness claim is made.
