# Native maintenance — 0.8.0 / 239

Validated locally on 2026-11-14 in the existing `feat/native-workspace` checkout. This adds the first native system-maintenance action; full Mole capability parity remains open.

## Product behavior

**Maintenance** is available through More, Navigate, the command palette and the **Fix previews and search** quick action. Flat task rows present Finder previews, Spotlight help and the existing background-helper review. A reserved inline status area avoids inserting a new progress panel. Review describes the effect before starting; Demo can inspect it but cannot run maintenance.

Finder preview refresh uses Swift/Foundation independently of the legacy Go service. The closed task type maps to `/usr/bin/qlmanage -r cache`, then `/usr/bin/qlmanage -r`. Installed Darwin 25.6.0 arm64 tool help advertises both. Its local man page and [Apple's archived Quick Look documentation](https://developer.apple.com/library/archive/documentation/UserExperience/Conceptual/Quicklook_Programming_Guide/Articles/QLDebugTest.html) describe the generator reset. That archive describes older generators, not every modern extension. Completion says **Refresh requested**, without claiming that Finder is repaired or every thumbnail has regenerated.

The [current Apple Spotlight guide](https://support.apple.com/en-us/102321) recommends checking included content and using Search Privacy to reindex an affected location. The page links it and explains the time cost. Native Spotlight administration and DNS refresh remain work; the installed `mdutil` help documents a root requirement for ordinary volume maintenance. Mole's pinned task catalog was inspected as a functionality reference. No reference code or scripts were imported or run.

## Ownership and boundaries

The service owns the entire two-step task, rejects overlap, stops on failure and checks cancellation before the next request. The actor-backed runner launches fixed commands without a shell, arbitrary command text or sudo. It discards stdin/stdout/stderr through the null device and sets a small explicit environment, avoiding unbounded output collection or undrained pipes.

Each command has a 15-second deadline. Timeout/cancellation terminates the owned child, escalating after one second if it remains running. Completion waits for its termination callback. Finder, quicklookd and other applications are not killed by name; cache directories are not manually removed. Stop explains that macOS requests already sent may still take effect.

The workspace prevents its own scan/cleanup actions from starting during maintenance. Application shutdown cancels and waits for the task. Result state survives page navigation within the session; persistent maintenance history is not implemented. This is a native local task, not a new web API or a global lock against other clients/software.

## Verification

All **130** release Swift tests passed. The 14 new checks cover exit status, unavailable tools, reuse, an owned child ignoring terminate, timeout escalation, cancellation, overlap refusal, continuous output, partial failure, retry, Demo/unknown/busy refusal, inline results, navigation without execution and shutdown waiting for the task. Test-only shell fixtures `exec` their sleeper and leave no grandchild. Production tasks use no shell.

Native GUI checks used the separate QA bundle, Demo home and port:

- More and Quick actions open Maintenance; the background-items link still works.
- Review text is readable, Demo execution is disabled and Escape returns to the page.
- Final 239 shows the preview-stack symbol; decorative images no longer introduce a misleading **Scan** accessibility label.
- Final light/dark page and dark review-panel checks showed readable text and controls. QA appearance returned to Light. Some screenshots show an inactive window; no frame-rate or animation timing is inferred.
- QA exited; Preview, installed service, system caches and Spotlight index were preserved. The Apple guide destination was checked without opening a browser in UI QA.

The exact packaged helper passed the native integration smoke, retaining scan/chart/plan/Trash/undo and verified-duplicate behavior. Candidate and QA passed strict signature verification. Go/web sources did not change and their suites were not repeated. [Machine-readable record](native-maintenance.json).

## Remaining scope

The real Quick Look reset commands were **not** executed during this pass. Actual host reset/recovery needs a deliberate live maintenance check. Child lifecycle fixtures prove the named outcomes, not a leak-free application lifetime or universal OS behavior. DNS, native Spotlight administration, wider diagnostics, persistent history and eventual sandbox/distribution feasibility remain open. This does not claim a general speed-up, complete security audit, reference parity or App Store readiness.
