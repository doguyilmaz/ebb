# Native Homebrew package management — 0.8.36 /282

Source commit `08ddcc5` extends the shared native Homebrew and Apps inspectors with reviewed pin/unpin and package removal. The overall product goal remains open. Packaging, exact-helper probes and owned-artifact cleanup are recorded in the accompanying JSON when complete.

## User flow

The inspector retains its update action and adds a native **Manage…** menu. **Keep this version…** pauses Homebrew updates; **Allow Homebrew updates…** changes that setting without starting an upgrade. Casks with their own updater explain that it can still change the app. Formula pin reviews explain possible compatibility effects on dependent packages.

**Remove package…** opens a separate review with the installed versions, checked app locations where applicable and Homebrew’s complete bounded dry-run output. Installed formula/cask dependents block formula removal and remain browseable in a small native scroller. The confirmation has a destructive role and no default Return shortcut. Pin settings must be known; a pinned package is explicitly unpinned in a separate reviewed action before removal. Casks require complete reported app locations, but removal does not require an upgrade archive checksum.

Formula removal includes every listed installed version. A formula with several installed versions uses Homebrew’s formula-only all-kegs flag; dependency refusal remains enabled. Cask removal never uses its force flag. Personal-data cleanup (`--zap`), dependency bypass and automatic removal of unused dependencies are not requested. Homebrew’s own uninstall scripts/directives may still stop helpers, change services or remove other files. The review states those effects and the absence of Undo. This is Homebrew package management, distinct from ebb’s measured app-file review and Trash/undo workflow.

Pinning, unpinning and removal have their own progress and named completion text in the existing fixed status area. Entering a page starts no package operation. Cancellation of review preparation cannot publish a late sheet. Started operations retain the owned busy state until their subprocess/preflight has drained, including when the user browses elsewhere.

## Runtime checks

- Typed actions are stored inside a short-lived, service-owned, single-use review. Public callers cannot construct that authority. Blocked reviews cannot execute, even if a UI caller bypasses the disabled button.
- Inventory decoding hashes each complete raw package object in canonical key order, including recipe fields the UI does not display. Duplicate package identities are rejected before any object can replace another object’s fingerprint. Unrelated package changes do not retire the selected recipe.
- New management preflights query the named package and explicit kind, rather than asking Homebrew to enumerate every installed package. The `--installed` inventory switch is deliberately omitted from those named queries because it selects the complete inventory. This narrows requested work; no host Homebrew latency benchmark or speedup is claimed.
- Removal reads Homebrew’s actual installed recursive dependents, including cask dependents of formulae. Declared/build-only dependency lists are not treated as removal blockers. It requests a dry-run, then repeats the dependency/dry-run checks after confirmation and rereads the selected recipe after that dry-run. Changed dependents, effects or recipe require another review.
- Removal output must be complete UTF-8 within 128 KiB; dependent output is bounded and parsed as valid package tokens. Nothing is scheduled from partial, malformed or oversized output. Literal argv and explicit environment prevent user text from becoming shell syntax or operation flags.
- Setup identity, configuration policy, cancellation and review expiry are checked again before a mutation. Cask removal reuses the native app identity/running-app checks and the scoped launch-triggered cancellation path. Pin changes do not unnecessarily require apps to close.
- A successful process exit is followed by an inventory read. Pin state must match the request; removal must show the selected package absent. An unreadable follow-up or an unconfirmed state is an explicit attention outcome, not a successful-removal claim.

The checks are not a transaction with Homebrew or the filesystem. External clients or trusted package code can still change state between reads. Cancelling does not reverse completed effects. Native app-launch notifications do not lock execution or enumerate every headless process. The existing standard-prefix, regular-account, noninteractive, no-sudo, no-auto-update and no-automatic-cleanup policies remain.

## UI review

| Before | After | Why |
| --- | --- | --- |
| The inspector could only review updates | A native Manage menu exposes pin/unpin and removal alongside the existing update action | Keep package lifecycle actions reachable from both package and app browsing |
| An update-only review model could mislabel other operations | Typed review headings, effects, confirmation and completion text | Explain the action the person actually requested |
| Removal details could become a long modal text block | Concise effects, bounded dependent list and a separate selectable preview popover | Preserve complete output while keeping the decision readable |
| Starting work could be presented as another expanding card | Existing fixed status area reports the named operation | Preserve the native list/content frames |
| A version comparison could imply a pin action installs an update | Pin/removal show installed versions without an upgrade arrow | Separate a setting change from installing software |

The full debug native suite passed **334 XCTest +218 Swift Testing =552 functions**. Focused Homebrew validation passed **39 runtime XCTest +23 native desktop Swift Testing** functions. This wave adds 19 functions. Existing native list/work/review/layout tests remain passing, and the package publisher’s 13 filesystem/signing tests passed.

The owned-process lifecycle fixture starts a temporary fake executable through the real process runner, creates/removes its own pin marker, removes only its empty fixture keg and checks neighboring bytes. Other fixtures cover formula/cask pin state, changed dependency/preview/unknown-recipe fields, a recipe change during dry-run, complete-output bounds, unconfirmed zero exits, cask bundle changes/running status and cancellation/drain ownership. A duplicate-fingerprint replacement case was reproduced during implementation and then fixed. One initial cancellation test needed a valid inventory response for its subsequent retry; that fixture-data failure is not reported as a product defect.

Fifty nonvisible AppKit/SwiftUI renders cover the new reviews and existing Apps workspace. New long-metadata reviews measure 550×380–541 in light/dark. The Apps native list frame stays equal across initial/read/running/failure/Demo states at 900 and 1112 width. Four representative images are retained; normal narrow and long dark inspectors, removal and blocked-dependency reviews were visually inspected. Nonkey host colors and rendered buttons do not prove live focus, keyboard, pointer, menu, sheet, trackpad or save-dialog behavior. No FPS, whole-app leak or full security-audit claim is made.

No real host Homebrew command, package mutation, user-app quit, normal-app restart or installed-service change was executed for this wave. All mutation tests use owned fixtures. Live native GUI interaction remains pending after the previously recorded `Sky Computer Use native pipe startup failed` failure.

## Primary references

Current behavior was checked against [Homebrew’s command documentation](https://docs.brew.sh/Manpage), [formula uninstall implementation](https://github.com/Homebrew/brew/blob/main/Library/Homebrew/uninstall.rb), [uninstall command](https://github.com/Homebrew/brew/blob/main/Library/Homebrew/cmd/uninstall.rb), [pin command](https://github.com/Homebrew/brew/blob/main/Library/Homebrew/cmd/pin.rb), [installed-use query](https://github.com/Homebrew/brew/blob/main/Library/Homebrew/cmd/uses.rb) and [JSON information selection](https://github.com/Homebrew/brew/blob/main/Library/Homebrew/cmd/info.rb). Source was read only; no external implementation or asset was imported. Custom/dual-prefix installations, Sparkle/App Store update orchestration and broader maintenance parity remain separate work.

## Prepared package and cleanup

The clean source commit `08ddcc5` produced `dist/native-refined/Prepared/0.8.36-282/ebb Refined.app`. Strict deep signature verification passed for the prepared candidate and closed isolated QA copy. Native integration, direct app removal/reset/undo, engine handoff and Demo service-review probes all passed against the exact packaged helper. The isolated QA copy retained its identity, environment and installer bytes. The normal target remained `0.8.31` /277, with its bundle fingerprint and observed PID unchanged; no normal-app restart or installed-service update was performed.

One attempt to open the isolated QA app again returned `Sky Computer Use native pipe startup failed`. It remained closed afterward. Live native interaction remains pending; the component renders and geometry checks are the UI evidence in this wave.

After all owned jobs drained, the identity-checked `macos/.build` tree and all 50 temporary renders were removed. Four selected images, prepared comparison builds, QA files and small evidence logs remain. Unrelated compilers in another project were inspected and preserved. The cleanup initially stopped at the separate render root’s `/tmp` versus `/private/tmp` spelling after already removing the build tree; the render identity was rechecked at its canonical path and cleanup completed. The build allocation total had not been persisted before that stop, so an exact freed-byte figure is not claimed. The temporary render allocation was 4,972,544 bytes. Disk-wide free-space movement is not wholly attributable to this task.

[Machine-readable results, package hashes and limits](native-homebrew-management.json).
