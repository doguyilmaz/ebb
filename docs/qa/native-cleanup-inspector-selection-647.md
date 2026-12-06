# Select a cleanup finding from its inspector

The item inspector puts **Select for review** above its secondary actions. The checkbox mirrors the native outline and adds or removes that finding from the shared checked draft. **Review this item…** still opens a one-finding review. **Review selected…** still uses the full checked draft.

The checkbox is available for reviewable findings. It is disabled during a working or disconnected state. Fully protected, ignored and guidance-only items have no checkbox. The action requires the same visible inspection, read, scan, filters and helper connection. This protects a new result that reuses an earlier finding ID or a selection changed while the checked view is open.

## Verification

- The fixture verifies the exact shared and one-finding scopes separately. An old inspection, refreshed read, different helper, disconnected source and fully protected finding cannot change the draft. Removing one finding retains the other selection and the current inspector.
- Mounted light and dark inspectors at 524 points show the complete checkbox label and the single-item review button in the 80-point footer. The existing Ignore and Note actions fit. The fully protected inspector retains its kept status and offers neither review selection nor single-item preparation.
- The isolated signed package checked an installer and a cache from the inspector. The native outline reflected both choices. The single-item review contained just the cache with a permanent deletion proposal. The shared review contained that cache and the installer with a Trash proposal. Both reviews were discarded before approval. The two isolated processes exited, and all 22 generated input and saved-scan fingerprints matched.
- A second packaged replay removed the cache in **Show selected**. One checked installer was left. **Back to filters** restored the original cache inspector with the updated unchecked state. Both live replays used the actual native controls through Accessibility and left no prepared reviews or recorded operations.
- The focused run passed 10 XCTest and 31 Swift Testing cases. The full run passed 1,071 XCTest and 327 Swift Testing cases, with seven opt-in XCTest skips. Prepared 0.8.401 build 647 passed strict signing validation and the five bound-scan helper checks. Build 646 retained its executable, helper and metadata hashes. Cleanup removed 2,239,975,424 allocated bytes of build and test scratch.
