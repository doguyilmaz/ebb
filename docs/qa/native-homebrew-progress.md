# Homebrew progress and result continuity

Prepared **0.8.111 /357**, source `1f99e55` on `feat/native-redesign`. This delivery addresses Homebrew feedback within workstreams 1 and 2; all seven parent workstreams remain open. [Source, package and verification record](native-homebrew-progress.json).

## Problem and change

The existing Homebrew banner already showed a running operation. It did not distinguish the preflight, command execution and final inventory read. A successful command followed by a failed inventory read produced the generic “needs attention” message; its important distinction was only inside Details. Leaving the page also lost the status-bar route as soon as work finished.

The runtime now reports three observed boundaries: validating the reviewed change, applying it through Homebrew, and checking the installed inventory. The third phase is emitted only after a successful command result. The native banner and the active-operation link use the same phase-aware title. These are phase descriptions, not estimated percentages or a claim to observe download/install substeps.

The previous inventory remains readable during work. Checking explicitly labels it as the previous inventory. A failed follow-up now says that Homebrew finished but inventory could not be checked, with an immediate instruction to read it again. An unconfirmed pin/removal outcome has its own message. Stopping during the final read retains the distinction that the command already finished; completed Homebrew changes are not portrayed as rolled back.

A completed package/catalog operation keeps an unread result link in the existing workspace footer when the user is elsewhere. Returning to Homebrew acknowledges it. Active work takes precedence over this result. Reading the inventory or preparing another review clears the old unread indication; no popup, new row or timer is introduced.

The banner stays 68 points tall and reserves a 104-point action slot for Stop/Stopping/Details. Status text has consistent available width and full text in its help description. There is no page/container size animation. [Checking, dark](native-homebrew-checking-dark.png), [follow-up failure, light](native-homebrew-follow-up-light.png), [result retained while on Settings](native-homebrew-result-away.png) are AppKit component-host renders, not live application screenshots.

## Execution and cancellation boundaries

The operation retains the existing single-owner service guard. Progress delivery is awaited, not detached. Cancellation and installation identity are rechecked after observer delivery before a mutating command, including the cask execution path. The native receiver accepts a phase only for the current request owner and cannot replace Stopping with a late phase. No service command, removal policy, package selection, review permission or command argument was expanded.

## Verification

- **46 XCTest +26 Swift Testing functions pass** across all Homebrew suites, including ten new runtime/state/layout functions. Existing formula/cask argument, stale review, running-app guard, cancellation, inventory retention and lifetime checks remain passing.
- Runtime tests observe command counts at each phase for catalog/formula work, distinguish stale/preflight/command/follow-up failures, hold each progress delivery while cancelling, and replace an owned executable during the observer callback to confirm that no command can start afterward.
- Native state tests retain work across navigation, reject late progress during stopping, preserve earlier inventory on follow-up failure and retain/acknowledge unread results.
- **20 same-host render states** cover idle → validating → applying → checking → follow-up failure at 900×704 and 1112×704, light and dark. The exact native table object and viewport frame remain unchanged. Painted phase/error/action text is checked using Vision OCR. A separate 1280×740 workspace test observes the result link on Settings, visits Homebrew and confirms that the footer link is acknowledged on return.
- **3 XCTest +10 Swift Testing functions pass** in the affected shared-shell/navigation and Apps → Updates suites. Total focused verification: **85 functions**. The Homebrew render run produced 65 component images; three representative images are retained here.
- At the original 357 checkpoint, live UI remained pending: acquiring the existing owned QA354 app returned `cgWindowNotFound`. That app and the normal target were not replaced. This does not prove live interaction timing, physical frame rates or whole-app memory behavior.
- No real host Homebrew command, package update/removal, application quit or installed service mutation ran. Runtime commands were injected; the executable-replacement check used a newly owned temporary fixture. No Go/web source changed, so their unrelated broad suites were not repeated.

The broader Homebrew screen design, custom/dual prefixes, real-package integration and reference-feature coverage remain open. Earlier live355 browser-registration and live356 detail-sheet gates are also still open.

The prepared package passes strict deep signature verification and reports version0.8.111, build357. All **83 prior comparison bundles /415 tracked files** retain their exact hashes. The normal target and running QA354 were not replaced.

Unused owned build, Go-cache and temporary render directories were removed after checking for open files: **1,375,670,272 allocated bytes /12,853 files**. Source, prepared-package, retained-render and all prior-comparison hashes were reverified after cleanup.

November 17 follow-up: [scoped live fixture acceptance](native-homebrew-live.md) now covers actual UI phases, stop, errors, recovery and navigation using injected operations. Real Homebrew integration remains open.
