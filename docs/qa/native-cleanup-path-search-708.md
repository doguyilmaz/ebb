# Locate the recorded paths behind Cleanup items

Clean up’s search can now take a path such as `Caches/Archive` or a pasted absolute path. Every matching item appears directly in the list, including items that contain protected locations. The existing safety, kind and action filters still apply. Selecting a match opens Locations with the same query filled in, so the recorded paths and their protection are visible without a second search.

The query looks through locations already returned with the scan. It leaves the checked draft as it was and performs no filesystem read. The matching item can still be selected and reviewed at its full scope. **Review whole item…** makes that distinction explicit, and the review continues to use the finding and scan identifiers to resolve eligible and protected targets.

Path matching runs off the main actor and checks for cancellation while reading large collections. The result is tied to the scan read and query. Returning from Show selected restores the active path query, inspected item and Locations state.

The search header counts matching items. Two findings may record the same protected path, so adding their recorded sizes here could overstate the size of the matches. A nested path appears in this search when the findings record it as a target.

## Verification

The 84 focused tests covered a match at the end of 12,501 recorded locations, a held earlier search response, reading one protected path that appears in two findings, and preserving the full review request and existing draft. At 1112 pt in both appearances, clicking the actual native row opened the protected result and kept the outline frame stable across search and draft navigation. The mounted tests verify layout and state. Foreground input and frame pacing remain open.

The prepared app passed strict signature verification. The native integration suite used the bundled helper with an isolated home. It verified finding-only review and discard, approval gating, Trash and exact Undo, partial execution, app-data scope and helper shutdown. All six signed-helper bound-source checks also passed.
