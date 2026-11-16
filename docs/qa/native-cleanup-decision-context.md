# Cleanup decision context

Candidate: `0.8.82` /328 on `feat/native-redesign`, final source `7d8e78d` (main implementation `8818e6d`). Release/signature verification and all 35 focused tests passed. Final packaged-app live replay is pending: the user explicitly prioritized project disk cleanup before that replay. This is not completion of the overall redesign.

## Observed problem

Live baseline327 showed a single-location cleanup finding as a large explanation-only Overview. The actual folder required switching to Locations, which showed “1 recorded locations”. Permanent deletion used a wrench icon. The location and its consequence could not be read together even though the inspector had space.

## Change

- Overview shows up to two recorded locations alongside the reason and removal impact. Each row keeps the parent/name, exact path in selectable text/help, estimated size and guarded Finder action. “Open list” / “View all N” enters the existing complete searchable/sortable list; no targets are dropped or newly selected.
- The preview takes a bounded prefix of the existing scan result. It does not read the filesystem, sort the entire collection or imply the displayed two are the largest. The full Locations list retains its off-main-actor index and native table.
- A single restrained impact surface joins the proposed action and its consequence. Permanent deletion, Trash, command and manual guidance have distinct wording/icons. Command fallbacks remain subject to review. Explicit manual guidance takes precedence over personal-data presentation; system protection and personal-data Trash policy are reflected without granting new execution authority. Actionless findings retain descriptive copy.
- Both inline and inspector location counts use singular/plural wording correctly; whitespace-only searches agree with the location index’s unfiltered result.
- The shared parent/name formatter keeps preview rows and full-list rows consistent. Headings, navigation and action footers retain their existing common geometry. Longer details scroll within the inspector; no nested preview scroller is added.

## Verification record

The focused suite covers existing cleanup selection, hidden selections, ignore/connection ownership, location preparation/cancellation, native table virtualization and footer geometry. New mounted tests cover two inspector widths in light/dark appearance, simultaneous single-file/impact/review visibility, a 10,000-location input with only two preview rows, and action-policy wording. An initial OCR failure read the curved apostrophe as ASCII; the test accepts those two exact transcriptions and retains all visibility/bounds assertions.

The initial release attempt stopped with `IO failure on output stream: No space left on device`. Identity-verified finished debug products were removed (330,121,251 logical bytes); prior packages, module cache and authored fixtures were preserved. The retry completed. A final semantic review retained explicit manual guidance for personal data. The final-source debug build succeeded, but two tests encountered another out-of-space error when saving PNGs. Removing the completed owned index and rerunning the identical compiled tests with `--skip-build` produced 14 XCTest + 21 Swift Testing passes, zero failures. The final release package passed strict/deep signature verification; the closed isolated QA copy was updated to328 with its identity/environment retained. No final 328 live interaction or removal is claimed.

This is a focused improvement to decision context, not approval of the overall visual direction or evidence of physical FPS, leak freedom, reference parity or cloud-provider safety. Product-wide composition/branding and the full coverage inventory remain active.

## User-requested disk cleanup and resumption

[Cleanup evidence](native-project-disk-cleanup-328.json) records 19 removed generated targets, 826,569,735 logical bytes and 696,016,896 allocated bytes. There was no additional worktree. All 58 comparison/QA packages, 2,211 source/work files and 367 QA fixture files retained their recorded identities/content; all package signatures passed. No shared Go/npm/Xcode cache or installed service was changed. Free-space readings changed more than the removed size because system/other activity also changed; do not attribute the entire disk-space increase to this cleanup.

Removed: the finished owned Swift scratch tree (including module cache), temporary 328 renders after retaining four images, `ui/node_modules`, `bin/ebb`, generated Cloudflare/web output, an old font-conversion virtual environment, temporary craft engine and old generated test/profiling binaries. Git history, branches, application comparisons, source, lockfiles, notes and test fixture homes remain.

To resume: restore web dependencies with `bun install --frozen-lockfile` in `ui` before web checks/builds; `make build` rebuilds the CLI/web assets. Allocate and record a new owned Swift scratch directory before a future build—the old313 scratch identity is now intentionally absent. The signed328 prepared app and isolated QA app already exist; first replay Overview → locations → back and exact review/discard in the isolated app without executing cleanup. Preserve all prior broad design, parity, duplicate, cloud and performance gaps.

Retained images (mounted components, not live screenshots): [workspace](images/cleanup328-cleanup-normal-light.png), [long details](images/cleanup328-cleanup-long-dark.png), [minimum inspector](images/cleanup328-decision-690-light.png), [wide dark inspector](images/cleanup328-decision-902-dark.png).


## Subsequent packaged replay

The unchanged Cleanup implementation was verified live in **0.8.83 /329**: Overview → exact recorded location list → Overview, correct singular count, permanent versus Trash impact, exact installer review/discard and retained/cleared selection all passed. No removal was executed; the authored installer hash remained unchanged. See [live replay evidence](native-expanded-folder-navigation.md). The earlier pending statements above record delivery-time status, superseded by this replay.
