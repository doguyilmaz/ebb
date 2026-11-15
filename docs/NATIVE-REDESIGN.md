# Native redesign workstream

Branch: `feat/native-redesign`, starting from `66644f7` on `feat/native-workspace`. The prior comparison candidate is `0.8.51` /297. Existing prepared applications and checkpoints remain; no worktree is used. The user's expanded November 16 brief supersedes conflicting presentation decisions, not unfinished functionality or safety obligations.

## Product direction

Latest review constraint (November 16): comparable panels must have coherent outer sizes, heading baselines, internal spacing and control sizing. The user specifically rejected the unequal “What stands out” / “Scan behavior” wrappers. This is a visual acceptance requirement across the product, not an isolated screenshot tweak. The current Settings/category work is not the approved final design language: aim for a more distinctive, refined product without bloat or a cheap card-dashboard appearance. Preserve native typography and behavior while strengthening the overall composition and brand.

Build a distinctive, readable native Mac utility around clear tasks and visible results. Keep the original ebb identity. Use native text/input/scroll behavior, consistent meaningful color, restrained motion, and layouts that make useful relationships visible. Room to read is valuable; large vacant containers and deeply nested cards are not. Features remain available to everyday users and detailed/developer workflows through progressive disclosure. Home must fit on initial presentation without an outer scroller. Do not treat passing component tests as evidence of attractive design or live smoothness.

The next navigation/quick-action design should explain tasks in short phrases and group related operations. It must preserve every current destination/action and native keyboard/accessibility behavior. A long undifferentiated action menu is insufficient. Settings needs a task-based information hierarchy; contextual hints replace a forced tutorial. Stop/scan icons and progress must communicate actual state without shifting the workspace. A successful redesign includes the entire journey from starting work through reviewing and understanding its result.

## Required work, retained in full

- Revisit Storage, Browse, Cleanup, Apps, Duplicates, Settings and secondary tools together. Improve readability, layout, brand character, discoverability and measured interaction responsiveness; preserve features rather than compressing everything or removing advanced screens.
- Browse: parent/hierarchy navigation, Blocks/Columns color relationships, Rings, hover/click response, list-to-chart relationships, readable side lists, purposeful space and pane expansion. Physical pointer/trackpad behavior remains unverified from checkpoint297.
- Homebrew: clear running/stopping/completed/failed feedback near the user's task and across navigation, with honest progress. No percentage without a measurable denominator. Review authority and cancellation semantics remain intact.
- Apps: warm icon presentation, cache/revision correctness, useful list/detail layout, selected-app scan freshness and safe refresh. Show last-checked time and stale/unknown state. Account for the existing disk-scan and live-inspection sources without falsely treating them as equivalent.
- Removal: compare actual open-source Pearcleaner/Mole behavior and ownership evidence. Investigate leftover LaunchAgent/service plist relationships, explain why items are associated or retained, and offer appropriate optional review. Weak name similarity is not authority to delete. Shared/protected/uncertain data remains kept. Improve discovery beyond reference coverage when defensible; no claim of parity until an explicit feature inventory demonstrates it.
- Duplicates: understandable alternative views alongside groups; selected-file/folder/location scope; images/PDF and other file comparisons, visual photo comparison, size/date/location differences and preview. Similarity and exact identity must remain distinct; perceptual resemblance must never authorize automatic removal.
- Storage sources: optional cloud-provider locations (iCloud, Google Drive, Dropbox, Mega and other mounted providers) and removable/external disks. Explicitly handle placeholders, offline state, filesystem identity changes, disconnection and sync deletion semantics. Do not download, traverse or remove unreviewed cloud data as a side effect.
- Quick actions, first-use contextual hints and Spotlight/search maintenance need further design and functional development. No lengthy tutorial. Review short explanations in long app/file detail screens.
- Earlier gaps remain: reliable binary slimming/recovery, updater coverage, broader discovery and maintenance, watch persistence/closed-app behavior, live motion/performance and App Store feasibility. See `NATIVE-COVERAGE.md`; no scope is silently dropped.

## First observed issues and implementation

| Before | After / intended verification | Why |
| --- | --- | --- |
| Recreated app cells clear their image and await even the actor's cached PNG | A bounded main-actor presentation cache reuses the exact-revision NSImage synchronously; cold reads stay outside the UI actor | Prevent a warm return from showing placeholder icons one by one |
| Homebrew state exists but sits in a quiet 13-point line | Fixed-height operation region with prominent action, an honest explanation, stop and error details; package-specific completion | Make ongoing work and its result easier to understand without fake progress |
| All quick actions are plain menu entries | Grouped native task surface with concise explanations, native dismissal ownership and keyboard focus | Help people choose an operation by intent |

At the start of this work, the Homebrew execution failure reported by the user has not been reproduced. Source inspection shows running state in both Homebrew and Apps Updates, plus a footer link. This is evidence of insufficient presentation, not proof that a process failed to start. Current work preserves real-operation review and uses controlled fixture tasks for validation.

## Reference refresh (November 16)

The current [Pearcleaner README](https://github.com/alienator88/Pearcleaner) lists services, PKG/plugin management, developer environments, updater orchestration, language/architecture pruning, app export, basic Steam support, Finder handoff, CLI/deep links, list/grid presentation and automatic removal observation. It identifies the project as source-available/fair-code. Each of these needs a corresponding coverage decision; the existing native coverage inventory is not proof of complete parity. In particular, PKG/plugin workflows, language pruning and Steam-specific behavior need explicit investigation alongside the previously recorded binary-slimming/updater gaps. This is a fresh documentation inventory, not a full source audit or permission to import code/assets.

The [Mole README](https://github.com/tw93/Mole) distinguishes the CLI repository from its separate native product. CLI scope includes app/LaunchAgent leftovers, cleanup, disk browsing, maintenance, live status, project artifacts, installers and binary slimming. The earlier user choice remains disk/application/system maintenance; paid-product fan/camera/microphone features are excluded. Current [CleanMyMac presentation](https://macpaw.com/cleanmymac) is a reference for task framing and hierarchy, not proof of any scanner's correctness. No downloaded reference application or script was executed.

In ebb's current source, `internal/apps/related_candidates.go` already discovers LaunchAgent candidates but retains historical helper relationships when exclusive current ownership is not established. This may be intentional retention rather than failed discovery. The user's leftover example must be investigated through metadata/ownership and the UI explanation before proposing removal. No real user plist is changed as part of this redesign.

## Validation and delivery

Use targeted reproductions first, then relevant full functional checks. Test late/cancelled responses, action ownership, wrong-path/revision rejection, retained data, failure recovery, resource bounds and actual native layouts. Measure performance separately from screenshots. Inspect live interaction where supported; report tool limitations without claiming a pass. Security/destructive-operation checks use owned fixtures, never user data. Test/reference software is not executed merely to inspect a repository.

Keep comparable `.app` candidates and existing branches. Remove only finished, identity-checked build/render artifacts. Normal/Preview/installed apps remain under the user's control. Packaging/signature, exact-source and verification evidence will be recorded per delivered checkpoint. The full redesign goal remains active until all required work is handled.

First delivery: `0.8.53 /299`, source `b56fb2a`. [Entry-point implementation and verification](qa/native-redesign-entry.md) records warm icon presentation, visible Homebrew work and the grouped Quick actions panel. These do not complete the Apps, Homebrew or global screen redesign. Next, make app-selection freshness and ownership understandable in the list/detail journey, followed by the main-screen and duplicate-comparison workstreams; preserve all earlier backend safety gaps.

Apps review checkpoint: `0.8.55 /301`, source `3e38ca8`. [Freshness, ownership explanations and reading context](qa/native-app-review-clarity.md) are implemented and verified, including the live recheck scroll fix. This improves the selected-app journey but does not complete the library/detail visual redesign or source-level reference parity audit. Main-screen hierarchy, duplicate comparison and Settings remain required next workstreams.

Apps browsing checkpoint: `0.8.56 /302`, source `fe88127`. [Native List/Icons browsing](qa/native-app-library-icons.md) adds a persistent reusable AppKit collection, verified path/keyboard selection and stable inspector context. Full native suite: 723 passes, two optional skips; final presentation checks: ten passes. The live isolated candidate passed pointer, keyboard, filter and layout/recheck reading-position checks. Investigate the recorded background AX search-cancel observation next, then continue the broader screen/ownership work; this checkpoint does not establish reference parity or complete the redesign.
