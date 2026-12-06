# Recheck the contents of a whole folder before cleanup

Build **0.8.523 /769** rechecks a cleanup target's directory and its ancestors for live macOS sync metadata. That check can miss a newly synced child when the user selects the enclosing folder as one Trash or permanent removal target. A read-only test reproduced both review creation and approval after the saved scan became stale.

Build **0.8.524 /770** checks descendant metadata at review preparation, approval and execution for runnable whole-folder Trash and permanent removal actions from a saved scan. It verifies folder identity, reads directory entries in batches and stops at observed sync boundaries, online-only entries, mounts or unreadable metadata. It requests no automatic cloud downloads and reads no file contents. Cleanup reports the affected path for a positive sync observation. An incomplete inspection asks for another scan before a whole-folder review.

If the check stops a running batch, the earlier receipt remains usable and the rest stay unprocessed. The previous scan is retained for reference until it is refreshed.

## Verification

- The candidate refuses the two stale review requests from the baseline test and reports the child location. No operation is recorded.
- In the two-item execution test, an earlier local file moves to the sandbox Trash. The subsequent folder check becomes unavailable. The saved scan remains intact, the second target's bytes are unchanged and the completed receipt restores the first file byte for byte. The stopped review cannot replay.
- Darwin traversal tests cover a normal local directory, a leaf shortcut outside the selected folder, injected sync and online-only metadata, a mount boundary and a same-path directory replacement. The check stops before opening the reported child folder.
- The full Go suite passed across 30 packages. Fourteen focused test functions passed under the race detector. The first full-suite invocation used a temporary directory with `tree` in its name, which collided with a CLI test's stdout count. The rerun used `/private/tmp`.
- Both prepared packages passed strict, deep signature verification. The new helper passed the seven packaged checks for selection, review, duplicates, source replacement and recovery.

The native marker cases inject observations while reading real local directory metadata. This is a local APFS fixture. Actual provider transitions and identifiers for unmarked custom roots still need verification. Filesystem changes can occur after any metadata check, and this check does not make a directory move atomic with provider state.

## Local whole-folder workload

Five alternating pairs followed one warm-up pair on an M2 Pro with warm OS caches. Each packaged helper inspected the same APFS fixture of 12,001 files in 60 child directories. Each run verified the bound scan and exact folder, moved it to the owned Trash, restored it through the recorded operation and matched the full contents fingerprint afterward. The neighboring file stayed in place.

| Stage | 769 median wall time | 770 median wall time | 769 median helper CPU | 770 median helper CPU |
| --- | ---: | ---: | ---: | ---: |
| Prepare | 1.4 ms | 17.2 ms | 1.9 ms | 17.6 ms |
| Approve | 0.7 ms | 15.3 ms | 0.5 ms | 18.0 ms |
| Trash | 8.7 ms | 22.3 ms | 5.1 ms | 19.9 ms |
| Undo | 22.4 ms | 22.1 ms | 57.8 ms | 54.1 ms |

Median helper RSS at the Trash response was 31.02 MiB on 769 and 31.14 MiB on 770. Median peak physical footprint over the helper lifetime through Undo was 16.30 and 16.53 MiB respectively. The samples include HTTP overhead and do not measure app rendering, cold storage, provider latency or per-request peak memory.

[Timing chart](../../dist/native/Comparisons/769-770/benchmark.html) · [Raw observations and verification](../../dist/native/Comparisons/769-770/verification.json).
