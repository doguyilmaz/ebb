# Recheck sync protection before cleanup

Build **0.8.270 /516** checks the current macOS sync metadata for an ordinary review's selected scan location. A saved scan carries its root into the check even if it predates filesystem identity binding or the recorded sync marker. The service checks during preparation, at approval, at start, and before each remaining file action.

When an unmarked location now reports native sync evidence, preparation or execution stops and explains how to update the scan or choose a local folder. A current snapshot can still explain its already-kept rows. An older actionable review stops even if a new snapshot now carries the protection marker. The native review disables confirmation after the conflict and offers **Scan current location** through the existing scan flow.

## Verification

- The legacy fixture exercises a local plan, a transition during preparation, a refusal before creating a new review, refusal at approval, and refusal to start a previously approved plan. The saved scan and authored file bytes remain intact.
- The two-file fixture changes the observed scope after the first action. The second file keeps its original bytes. The first receipt retains its Trash location and history entry, the saved scan remains available, and the partial review cannot replay.
- An already-marked fixture covers explanations for kept rows and rejection of earlier runnable actions. Server checks cover the `scan-location-protected` conflict, existing incomplete-cleanup receipts, and the review queue and discard flow.
- Eleven focused Go test functions passed with the race detector in a read-only, network-isolated Linux container with bounded resources. All Darwin Go packages and test binaries compiled. The native app and helper passed deep signature verification. Build 515 retained its recorded hashes.

The transition fixtures supply native metadata observations at the application boundary. Live provider changes, unmarked custom provider roots, and the response time of the additional metadata checks on external storage remain open.
