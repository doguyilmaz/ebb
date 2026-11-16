# Native map navigation follow-up — builds359–360

Sources `a3b99c8` (hover handoff) and `b984477` (service-path breadcrumbs). Prepared comparison versions are **0.8.113 /359** and **0.8.114 /360**. [Machine-readable evidence](native-chart-hover-handoff.json). All seven parent streams remain open in [the delivery index](../NATIVE-REMAINING.md).

## Confirmed defects and changes

A reused map layer retained its old hover `opacity` animation when folder navigation reset its model opacity to 1. The presentation animation could still apply the old dimming target during the new folder morph. The new regression injected an in-flight native opacity animation and failed once in each of Rings, Blocks and Columns before the fix. Rebuild now retires that old hover animation while preserving layer reuse and the existing folder-path/color transition. Keyboard navigation and Reduce Motion behavior remain covered.

Live QA354 and then QA359 reproduced a separate navigation failure: selecting a breadcrumb at an existing canonical `/private/tmp/...` location produced “path is outside the scanned folder”; the parent button worked. `standardizedFileURL` rewrote the existing local path to `/tmp/...`. That output was then sent as a service navigation target. A nonexistent path alone did not reproduce the alias rewrite, so the regression creates and removes its own existing temporary directory. The existing-directory regression plus above-root traversal check failed with four assertions before the fix. Breadcrumbs now perform lexical component cleanup without consulting the local filesystem, preserving service path spelling. Root bounds, relative paths, sibling prefixes, Unicode, literal URL characters and deep ancestors remain covered. Backend scan-root and removal checks are unchanged.

## Measurement and verification

The accepted final test selection passes **39 XCTest functions and 16 Swift Testing functions**, including both breadcrumb forms, native map hover, presentation-path hit-testing, keyboard/accessibility stale-action guards, chart layout/contrast, shared contents handoff and expanded-map admission. No backend implementation changed; this wave does not claim a new full Go/security audit.

The new response measurement consumes each result and records dense-map highlight work, byte-label formatting and folder round trips. These are synchronous offscreen debug-component measurements, excluding compositor/display frames and live input latency. Byte formatting was not a measured bottleneck. An experimental conditional-opacity assignment did not show a useful improvement and was reverted. **No speedup, FPS or whole-app smoothness claim is made.** Raw before/experiment/accepted measurements are retained in the JSON.

CUA access recovered in this wave. QA359 launched with its existing owned SampleDisk environment; live pointer entry into Copies and center return to its parent worked, with stable settled panel/header placement. This does not prove frame-by-frame motion or the old duplicate first-frame issue. QA360 verifies root breadcrumbs in both normal and expanded maps, intermediate breadcrumb return, expanded Blocks/Columns pointer entry, Command-Up, Escape restoration and chart file-detail presentation. The file sheet is 660×440; expanded location text fits and Escape dismisses it. Settled captures retain bounded layouts; physical frame timing remains unmeasured. Final preservation/cleanup checks are recorded in the JSON.

## Remaining acceptance

Keep full-page loading/empty/error/refresh checks, duplicate initial painting, broad chart/list design, actual trackpad/pointer frame timing, whole-app memory/leaks, app-removal/reference parity, real cloud/disconnection journeys and distribution readiness open. Recovered CUA access does not retrospectively validate Homebrew357, Apps355/358 or all file-detail356 paths. No real user files are removed for this verification.

## Preservation and cleanup

Both new prepared comparison bundles remain available. The 430 recorded files in 86 earlier bundles and all six owned PNG/PDF preview files were hash-verified again after cleanup. After all build/test processes exited, UID/inode and open-file checks allowed removal only of this wave’s build scratch and isolated Go cache: **1,368,477,696 allocated bytes /12,814 files**. Source, logs, prepared apps, shared caches and user data were retained. No worktree was created.
