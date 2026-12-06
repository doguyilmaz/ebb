# Homebrew live interaction acceptance

November 17, 2026. Production source `b2dfd58`, including the Homebrew progress change `1f99e55`; current prepared application remains **0.8.139 /385**. This pass adds reproducible QA infrastructure, not a shipping behavior change or a new product version. All seven parent workstreams remain open.

## Isolation and reproduction

`macos/InteractionFixtures/Homebrew` is outside SwiftPM production/test target discovery. Its separate entry point links the existing debug `EbbWorkspaceView`, `BrewState`, native package table, inspector, operation strip, review sheet and footer. The current linker excludes shipping entry-point objects from both current and older debug builds.

The injected inventory contains only `studio/tools/aurora-tools`, version 1.0.0 with version 2.0.0 available. The injected performer emits the three real phase values and waits for **Next phase** at each boundary. It changes only fixture memory, never invokes Homebrew, never opens an engine connection and never writes package data. `EBB_SANDBOX=1` keeps default native services in Demo; the fake status enables the injected Homebrew UI. This is a Homebrew-specific harness, not a general-purpose integration environment. Do not use unrelated operations as evidence.

Build with an existing ARM64 debug scratch directory, then run the builder:

```sh
rtk proxy env DEVELOPER_DIR=/Applications/Xcode-26.6.0.app/Contents/Developer /usr/bin/xcrun swift build --package-path macos --scratch-path /private/tmp/ebb-brew-live-build --jobs 1 --product EbbDesktop
rtk proxy env DEVELOPER_DIR=/Applications/Xcode-26.6.0.app/Contents/Developer python3 scripts/qa/build-native-interaction.py --fixture Homebrew --scratch-path /private/tmp/ebb-brew-live-build --output '/private/tmp/ebb-brew-live-385/ebb Homebrew Final Interaction QA.app'
```

Choose a fresh output path on repeats. Compilation/signing happens in a temporary staging bundle; a failed compile does not publish a partial application. The script compiles the harness in Swift 6 mode and checks its ad-hoc signature. Launch the resulting application through native UI tooling. All interactions below were performed through CUA, using current accessibility state.

## Observed live flows

1. **Read and review:** Read inventory displays the exact formula identity and 1.0.0 → 2.0.0. Review update opens the existing review sheet; Update package starts the actual `BrewState` flow. Duplicate mutation/scan controls disable while work owns the operation.
2. **Phases:** Validation shows “Checking the reviewed Homebrew change…”. Execution shows “Updating aurora-tools…”. Follow-up shows “Homebrew finished · checking installed versions…” and explicitly says the list still shows previous inventory. The package row and inspector remain visible during work.
3. **Stop:** Stop during held execution shows “Stopping Homebrew…” with the disabled Stopping button. Releasing the fixture continuation completes cancellation and restores controls, with the existing warning that completed changes may remain. This deliberately held continuation tests ownership/UI, **not real subprocess termination latency**.
4. **Command failure:** Selecting Command fails and advancing execution shows “Homebrew needs attention · previous results are kept”. Details exposes the injected error. Escape dismisses it. The original 1.0.0 inventory remains visible.
5. **Follow-up failure away from the page:** Select Inventory check fails; advance an update to its final read; navigate to Settings. The active footer tracks that phase. Completing the injected failure leaves a result link saying “Homebrew finished · inventory couldn’t be checked”. Clicking it returns to Homebrew and acknowledges the footer result. The operation strip says the command completed and instructs Read inventory again. The previous 1.0.0 list is still retained.
6. **Recovery:** Read again replaces stale inventory. Updates becomes empty; Show all installed reveals 2.0.0 and No update reported. The error/Details state clears.
7. **Success:** In a fresh final fixture, a complete update shows “aurora-tools update finished · installed inventory checked”. Updates becomes empty. A subsequent successful catalog refresh shows its distinct operation label and completion, with “Catalog refreshed here” plus its timestamp.
8. Both fixture applications were closed through Command-Q and their exit confirmed. The normal running ebb Preview application was left untouched.

Live screenshots were visually inspected in the interaction transcript for inventory, stopping, follow-up failure after return, and successful catalog completion. The sampled list boundary/status region stays in place and text/actions remain readable. This is visual observation, not a physical frame-rate or pixel-diff measurement. Earlier same-host geometry/OCR tests remain documented in [progress evidence](native-homebrew-progress.md).

## Harness corrections and limits

The first harness compile correctly rejected a cross-actor access under Swift 6. The fixture operation was moved to its explicit main-actor method and compilation passed. The first live harness did not model the catalog-refreshed timestamp; this produced an intentionally unknown footer alongside successful refresh. That fixture fidelity omission was corrected and the final live refresh verified its timestamp. Neither was a production defect. No new production defect was established by this pass.

A full debug product build and both final harness compilation/signature verification passed. Production source and tests were unchanged, so the earlier 85 focused functions are prior evidence, **not claimed as rerun here**. The existing real-runtime injected command, stale review, cancellation and ownership suites remain relevant but do not replace real installation integration.

Still open: actual host Homebrew integration, custom/dual installation prefixes, real subprocess progress/cancellation latency, larger inventories, casks/pin/removal live journeys, broader Homebrew design, keyboard/VoiceOver coverage and measured frame pacing/memory. No real package update/removal or service mutation ran.

## Artifact handling

The first build terminated with a disk-full error; it was resumed in the same scratch after confirming no compiler remained. It then completed successfully. Three inactive redundant QA app copies (Quick Actions 382, Quick Focus 383 and intermediate Maintenance 384) were removed: **129,040,384 allocated bytes**. Their corresponding prepared comparison bundles, fixture data and final Maintenance 385 QA app were preserved. Executable content was compared excluding ad-hoc signature differences; helper/icon bytes matched. No other project/system cleanup was performed.

Final QA artifact: `/private/tmp/ebb-brew-live-385/ebb Homebrew Final Interaction QA.app`. This is an injected debug harness; compare product designs using the preserved prepared 385 app, not this fixture banner.

After final acceptance, the inactive debug scratch and superseded first Homebrew fixture were removed: **492,093,440 allocated bytes /7,363 files**. Together with the earlier redundant copies, this pass reclaimed **621,133,824 allocated bytes**. All **112 comparison apps /560 files** and the final fixture retained exact hashes across cleanup. [Artifact record](native-homebrew-live.json).
