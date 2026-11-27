# Show multiple possible apps for one background helper

Build **0.8.498 /744** distinguishes a program path inside an app from a reference declared in a helper's plist. The list and inspector take their app title and icon from the direct program path. For a wrapper or a declared association, they keep the service label and configuration name so the user can identify the actual helper.

If macOS reports several app bundles for a declared identifier, **Review** includes the helper and **App references** lists the possible locations. It exposes up to eight distinct paths and says when more were reported. Search accepts the declared identifier, configuration or any displayed possible path. Each matching application can show the same observational reference in Apps, including when an earlier app record joins it by the declared identifier. The join compares path bytes so a different Unicode spelling cannot stand in for the configured path.

The displayed candidates are informational. Existing item-specific rules continue to determine when a per-user LaunchAgent file can enter a removal review or when the user's startup setting can be changed. The candidate list does not supply service registration or ownership proof.

## Compare builds 743 and 744

Open **Background helpers**, use **Review** or find the helper by identifier, then expand **App references**. For a plist with an external program and a declared identifier matched by two app bundles, 743 can label the helper as the first returned copy. In 744 both returned locations are visible under the declared service label. In Apps, a direct program declaration and an ambiguous identifier have separate explanations.

## Verification

Sixty XCTest cases and nine Swift Testing cases passed. The fixtures cover resolution limits, repeated paths, byte-distinct Unicode spellings, exact installed and historical joins, search, and the established check and review boundaries. The initial reproduction caught Foundation converting a composed path to decomposed characters. The final test verifies that the parser preserves the original spelling. The exact-path lookup over 6,000 in-memory configurations returned every matching reference in 0.96–2.13 ms across seven debug samples. This excludes inventory and Launch Services reads.

The mounted AppKit captures show the expanded evidence with two possible paths in light and dark appearances. Real dual-installation Launch Services behavior and the owner's original Pearcleaner configuration remain outside this fixture. [Open the captures](../../dist/native/Comparisons/743-744/background.html).

The prepared bundle passed strict local signature verification. The packaged helper passed the isolated absent-app and bound-scan probes. A native store replay used the same helper to verify observation, the empty initial selection, exact data-only Trash and byte-for-byte Undo. The probes use generated files in isolated homes.
