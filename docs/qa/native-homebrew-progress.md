# Homebrew progress and result continuity

Prepared **0.8.111 /357**, source `1f99e55` on `feat/native-redesign`. This delivery addresses Homebrew feedback within workstreams 1 and 2; all seven parent workstreams remain open. [Source, package and verification record](native-homebrew-progress.json).

## Keep the updated package in view

Build **0.8.225 /471** carries the common ebb frame into Homebrew. The operation state stays above the search, inventory and package inspector. The footer keeps the catalog’s recorded freshness visible and opens an installation popover with the exact executable and last inventory read.

| Before | After | Why |
| --- | --- | --- |
| The detail followed the filtered list after an update | A package opened by the user or updated through a review stays in the inspector. Show in list clears the filters and scrolls to it | The new version can be read alongside the result even when another package still needs an update. |
| Changing selection during an update separated the inspector from the operation | View package opens the operation’s package while allowing the existing list and filters to remain in use | Work and feedback stay tied to the reviewed target. |
| A command or final-read failure could leave actions enabled against the earlier inventory | Review of another package change waits for a successful inventory read. Previous versions remain available as reference | The person sees the previous read and an immediate recovery action. |

The mounted workspace keeps its 345 × 368 point list viewport through idle, applying, verification, failure and filters, at 900 and 1112 points in both appearances. It retains a native virtual table and the existing three execution boundaries. [Build 470](images/homebrew470-light.png), [build 471](images/homebrew471-light.png), [verification](images/homebrew471-verifying-dark.png), and [recovery at 900 points](images/homebrew471-read-required-dark.png).

Two foreground passes of the updated macOS replay passed all 52 actions and checks. The run leaves one update in the list after verifying the other package. It visits that second package during execution, returns with View package, reads the verified version while still in Updates, reveals its native row and opens Installation info. Both passes reported localized movement during short idle checks. The subsequent package-row and version checks passed.

A separate live fixture returned a failed final read after the update command. The inspector marked the earlier version 1.0.0 and disabled both Manage and Review update. Read again displayed 2.0.0 with the same package still open. The state regression also keeps package reviews disabled when the first retry fails, and re-enables them after a successful retry. The live fixture drives injected Homebrew responses. Actual formula/cask upgrades, alternate prefixes and physical display-frame timing remain open.

The focused run passed 50 XCTest and 39 Swift Testing functions. The full Swift suite passed 860 XCTest and 274 Swift Testing functions, with seven optional XCTest skips. The final packaged helper passed its existing owned app-inspection, review, reset, removal and restore checks. Both prepared bundles passed signature verification and 470 retained its executable, helper and metadata fingerprints. The inactive build, render and fixture trees represented 1.57 GB of allocated blocks when removed.

## Verified package versions

Build **0.8.216 /462** keeps the reviewed package name visible through preflight, execution, verification and failure. The fixed-height result strip distinguishes a verified target version, an unchanged installation, a different observed version and a missing version. A readable follow-up replaces the list in all four cases. A failed read keeps the earlier inventory and offers Read again.

Verification matches the reviewed package kind and token. A cask with the same token as a formula cannot supply the formula’s result. Reordering installed versions leaves the result unchanged. When the upgrade retains an older keg and adds the reviewed version, the result identifies the version that was added.

The first native fixture stopped on Read inventory. The macOS crash report traced it to Swift’s main-actor isolation check in the injected inventory reader. The UI now declares main-actor service callbacks, and BrewService continues to run process and inventory work on its own actor.

The gated layout test checks the actual package labels and the same table instance and bounds through preflight, execution, verification and a failed final read, at 900 and 1112 points in both appearances. The state tests exercise all four outcomes, previous-inventory recovery, cancellation and result persistence across navigation. Native interaction uses a controlled fixture that does not execute Homebrew commands. Real formula and cask updates, alternate prefixes and subprocess timing remain open.

The 50 focused XCTest cases and 27 Swift Testing cases passed. The recorded native flow passed twice with 39 executable checks and actions per pass. Each run starts with a fresh fixture, completes a no-change update, then verifies a 1.0.0 → 2.0.0 update in the strip and the installed package inspector. Build and boot the Homebrew fixture as described in the [live interaction setup](native-homebrew-live.md), then run the saved [macOS test](../../macos/InteractionFixtures/Homebrew/qa-homebrew-version-result.yaml).

```sh
argent e2e run macos/InteractionFixtures/Homebrew/qa-homebrew-version-result.yaml --device macos-app-com.doguyilmaz.ebb.brewinteraction.qa
```

The full Swift suite finished with zero failures across 855 XCTest entries, including seven opt-in skips, and 267 Swift Testing cases. The prepared bundle passed strict signature verification. Its bundled helper passed all 15 owned application-inspection checks. The inactive build, fixture and render directories released 1.52 GiB. Prepared apps remain in the comparison archive.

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
