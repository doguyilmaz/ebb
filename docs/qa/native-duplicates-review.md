# Duplicate review clarity

| Before | After | Why |
| --- | --- | --- |
| A small monospace line combines filename and full location | File name leads in system typography; its parent is a separate, middle-truncated line | Users can distinguish the files without reading a wall of path text |
| Saved 4.2 MB results appear beneath the newly selected 10 MB setting | Last-search root, time and recorded threshold are separate from the next-search setting | Changing the next search must not imply that old results were filtered |
| Footer keeps the engine's initial wasted-byte estimate after Keep changes | Extra bytes are summed from the actual copies selected for review | Shared allocations can give identical-content copies different reclaimable sizes |
| A removed stored Keep choice can leave every row visually unselected | The visible Keep marker, extra paths and byte total share one fallback rule | A valid remaining copy must visibly stay kept |
| Trash-only generic plans use a generic remove button and permanent-deletion warning | All review contexts describe the actual runnable actions; Trash-only plans explicitly say Move to Trash | The user should approve the action that will actually run |

The engine now saves the effective `minSize` in duplicate results. This is an additive optional API field, regenerated into the TypeScript contract. Older saved results and older engines do not need it; the native UI leaves an unknown threshold unspecified rather than substituting the current control value. Search filters and hashing behavior are unchanged.

A unit fixture with reclaimable copy sizes of 10, 20 and 40 bytes changes the extra-copy total from 60 to 30 when the 40-byte copy is kept. The paths exclude that kept copy. A refreshed group retaining its ID but losing the preferred path falls back to its first visible copy for both the Keep marker and review list. This is selection/accounting validation; it does not measure APFS space recovery or rehash saved files before planning.

Full locations remain in tooltips and accessible Keep labels. The copy row offers Copy location and Show in Finder in its native context menu. Existing Finder buttons and review-before-Trash behavior remain available.

Validation: complete Go suite, Go vet, race checks for duplicate search/app orchestration/server, generated API consistency and UI TypeScript typecheck passed. The release Swift suite now includes selection accounting, legacy/new result decoding and mixed/manual/blocked action-summary cases. A runnable permanent-delete, command or unknown action must never receive the Trash-only label. Final GUI and package results are recorded below.

Final candidate: Refined `0.7.5` / `229`, strict packaged signature verified. All 101 release Swift tests pass. The native smoke with the packaged helper passes, including isolated Trash/undo; its owned temporary fixture is cleaned automatically.

Native GUI verification used the existing separate demo home and port 47438 at the minimum 1200-point width. The older saved result loaded without a threshold claim. A 1 MB search at 04:41 recorded its actual threshold; selecting 10 MB retained the 1 MB result and showed that the size applies to the next search. Searching at 10 MB produced the explicit empty state and disabled review. The native row context menu exposed Copy location and Show in Finder, then was cancelled without changing the clipboard. Light and dark row layouts were visually inspected; most controls in this duplicate pass were captured in an inactive window, so an active-control palette comparison is not claimed.

The final light pass searched at 1 MB at 04:48, selected Movies/trip.mov to keep, and opened a one-item plan containing only Desktop/old/trip copy.mov. The plan summary, action button and recovery note all described Move to Trash. The confirmation stayed unchecked and the action disabled. Go back retained the Keep choice; no cleanup ran through the GUI. QA was closed afterward, with Preview left open.

This pass does not establish performance or memory behavior for a single group containing thousands of copies, content revalidation of old results before planning, or full product/security parity. Focused source self-review found no further actionable regression in this change; it is not an independent review.
