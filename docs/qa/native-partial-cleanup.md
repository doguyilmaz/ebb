# Partial cleanup results — 0.8.9 /255

Date: 2026-11-14. Same checkout and branch; no worktrees, host service migration or user-data cleanup.

## Reproduced failures

Two new real-file regression tests failed before the fix. When an action finished but its history append failed, the executor incremented its done count but returned no operation receipt. The server then dropped the entire result behind a generic HTTP 500 body. The native sheet returned to the original review with a runnable-looking button, although the engine already refused execution of that consumed plan. No claim is made that the engine actually replayed a finished plan.

## Before / after

| Before | After | Why |
| --- | --- | --- |
| A history error erases the completed action from the response | Preserve its receipt, mark the unsaved history and stop before the next item | A real file change must remain visible even when bookkeeping fails |
| HTTP failure hides all execution results | Keep HTTP 500 and an explicit `cleanup-incomplete` envelope with the matching result | Preserve failure semantics and the actions that already happened |
| A failed request returns to an apparently executable review | A terminal result shows completed and unprocessed items; a new review is required for remaining work | Avoid misleading repeat actions without weakening engine refusal |
| Result summary has no count of untouched, unvisited items | Separate unprocessed count and item rows | Not processed is different from failed or kept |
| Every cleanup clears unrelated and unfinished selections | Remove completed selections; retain unfinished and unrelated work | The person does not need to reconstruct what remains |
| Unsaved history could imply an automatic restore exists | Explain the missing receipt and expose the exact Trash location in Finder | Recovery guidance must match the available evidence |
| Long issue Details inherits a two-line limit | Explicit unlimited wrapping and a selectable bounded native scroll surface | Error details need to be readable without turning the main result into a technical wall |

## Contract and ownership

The updated engine advertises `cleanup-results-v1`. Successful result fields remain compatible; `unprocessed` and operation `logError` are additive optional JSON fields. The execution error envelope contains `error`, `code` and `result`; the existing HTTP failure status is retained. Approval, expiry and other preflight refusals use their existing error shapes and codes.

The native client has a specific `executePlan` boundary. It accepts a partial receipt only for HTTP 500, `cleanup-incomplete`, a fully decoded payload and the requested plan ID. Generic POST retains its ordinary throwing behavior. A successful legacy engine response without the new fields remains supported. The web sheet similarly keeps only validated matching receipts; its generic API client still throws.

The executor records the actual action in memory before writing its history file. Append failure annotates that receipt and stops further actions. The app refreshes its working tree from the completed receipt and never silently replays that plan. A failure to save the updated scan is reported as additional attention rather than replacing an earlier execution error. This is not a durable recovery journal for a lost HTTP response.

## Native QA and verification

The generated sandbox home contains disposable installers only. Native review and result keep the same 820 × 560-point size for two items. The initial native flow displayed one completed Trash action and one unprocessed file, retained the remaining cleanup selection and offered no execution action. Show in Trash selected the exact generated item in Finder; Finder moved it back to Downloads. Both complete file hashes matched, including the untouched second installer.

Final test counts, exact helper identity, light/dark observations, final normal cleanup/Undo and allocated build cleanup are recorded in [the evidence record](native-partial-cleanup.json). The packaged integration smoke also forces a real history-write failure, verifies the retained Trash receipt and byte-preserved pending file, checks the 409 replay refusal, and restores its generated files directly. It does not claim a history-based Undo for an intentionally unsaved record.

## Final native observations

The final QA copy passed the same partial scenario in Dark appearance. The complete issue message and filesystem path wrapped without ellipsis; Escape closed Details while retaining the result. The summary showed one completed action and one unprocessed item with no repeat-execution action. After closing the result, the remaining cleanup group stayed selected.

The injected history target was removed and its exact original log restored. The final package then completed an ordinary one-item Trash operation and Put back through Removed files. All 7,340,032 original bytes matched their initial SHA-256. The original log remains an unchanged byte prefix followed only by that normal Trash/Undo pair. The added disposable installer was removed, Light appearance restored and the QA app quit normally. The installed 0.1.6 process and Preview process stayed running.

Final verification: 454 Go root tests, 200 focused race root tests, vet, 164 XCTest cases plus 12 Swift Testing functions, and 73 web tests with typecheck/build. The final embedded assets passed server/asset checks. Both packaged native integration (including the real forced history failure) and handoff smoke passed against the helper identified in the evidence. Strict candidate/QA signatures passed. Owned SwiftPM intermediates were removed after all jobs and QA ended; the allocation is recorded in the JSON evidence.

## Limits

Physical disk exhaustion, process/power loss and transport-response loss are separate failure modes. Executor cancellation tests preserve completed receipts, but cannot prove a disconnected client receives a final response. A failed history append has no reliable automatic Undo record; Finder recovery uses the returned exact Trash location. Native polish, performance/memory profiling, feature coverage and distribution work remain active. The legacy installed daemon and comparison packages stay unchanged.
