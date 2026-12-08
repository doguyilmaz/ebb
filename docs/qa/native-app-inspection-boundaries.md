# Descendant boundaries in cleanup plans and inspections

Unshipped code after `da55689` on `feat/native-workspace`, in the same checkout. The prepared app remains **0.8.34 /280**. No app package, UI/schema change, installed helper or service update is included. The direct app inspection/context/plan/native UI connection remains in progress.

Two regression cases failed on the prior code, then passed after the fix. The pre-fix output is retained at `/tmp/ebb-native-285-boundaries-before.log`.

1. A whole-folder cleanup plan checked sync flags above the selected node and mounts below it, but did not refuse a recorded sync-root or partial-inspection folder **inside** the selection. An owned directory fixture with an injected child flag produced an unblocked parent item. The planner now refuses these enclosing removals. A known small sibling file in the same parent remains eligible; the refusal does not turn an unrelated child's boundary into a blanket file-level block.
2. Inside a fully selected inspection subtree, an offline/dataless small file could be folded into the folder's zero-allocation summary without retaining incomplete evidence. The builder now gives that file an explicit partial node and marks its containing folder partial. A whole-folder selection cannot become complete evidence by folding away the placeholder. Ordinary non-inspection scan behavior remains publishable and keeps its existing allocation accounting.

The common planner path makes one combined descendant-flag query; detailed reason queries happen only when a boundary is present. These are recorded-tree checks at **planning** time. Fresh subtree provenance at direct-app execution still belongs to the pending measured-context bridge. This does not claim to prevent every concurrent namespace/provider change or prove an atomic filesystem snapshot.

Verification covers two new regression functions, the full Go suite/vet and focused clean/walk/apps race run, with exact results in [the JSON record](native-app-inspection-boundaries.json). The first test uses actual owned files/directories plus synthetic tree flags; the second injects native dataless metadata into the shared builder. No live iCloud/provider operation, mounted external volume deletion or user-data removal was performed. The failing unit cases are evidence of these specific prior boundary omissions, not a report of observed host data loss.

| Before | After | Why |
| --- | --- | --- |
| Selecting a parent could bypass a recorded nested sync/partial boundary | The parent plan item is blocked with a specific reason | Removing the parent includes its protected/incomplete descendants |
| A small offline file could lose its incomplete marker when folded | Explicit partial file plus partial containing folder | Preserve inspection completeness evidence independently of allocated size |
| A folder-level boundary might be applied too broadly | A separately known small file remains eligible in the same parent | Keep the guard specific to what the selected operation includes |

The Apps feature work still needs private per-volume measured contexts with expiry/retained-memory bounds, exact allowed target membership, current metadata/config/protection/shared-data checks, existing work admission/approval/Trash/undo integration, native discovery/intake/inspector states and owned-fixture end-to-end plus live UI verification. No fresh Swift/web or visual/FPS/leak audit is claimed by these Go changes.

After all owned jobs terminated, **104.14 MiB allocated** of the exclusively created race cache were removed after checking its recorded directory identity. Test fixtures were cleaned by owners. Existing apps/service were preserved; no Swift build or worktree was created.
