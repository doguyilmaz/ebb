# Installer discovery across app inspections

Build **0.8.365 /611** keeps the last installer search in the connected library. Opening an app and returning shows the other candidates and the time of the previous check. **Check again** is explicit. During refresh, the prior results remain readable, and a failed refresh says which check is on screen. Reconnecting clears the search and discards replies from the earlier connection.

When the installer result includes multiple copies with the same bundle identifier, the panel explains that the file check will consider the other copies. Opening a candidate submits its verified peer paths along with the selected path to the existing catalogue and file inspection. The engine reads their current metadata and retains its existing shared-file proof. The requested app remains the inspection target. When there is insufficient room for the group, the request leaves the previous scope intact.

## Verification

- The desktop transport fixture received the selected path and the same-identifier peer in both the catalogue request and the file check. The unrelated installer result was absent. The chosen app remained selected. Another fixture item with a changed identifier still refused the stale suggestion.
- The packaged helper read two owned copies beneath separate custom vendor roots. The initial catalogue missed the second copy. The combined request exposed it, then the inspection named it in kept preferences, container and browser-registration evidence. Attempts to add the shared files to review were refused. Fixture-only removal and Undo elsewhere in the smoke restored the original bytes.
- An isolated native test window hosted the production SwiftUI panel with an injected receipt reader. Two unchanged Argent replays passed 24 action, condition and readiness steps each. Pointer input opened Archive Studio. Reopening showed Studio Preview while the read counter stayed at one. **Check again** advanced it to two, and Escape returned to Archive Studio. Both runs started from a new process and a zero count. The live fixture proves this panel interaction. The transport and helper fixtures verify the inspection handoff separately.
- The final package passed strict deep signature verification. Its version and build are **0.8.365 /611**. The 610 app desktop, helper and Info.plist matched their earlier fingerprints.
- The full Swift run passed 1,046 XCTest cases and all 321 Swift Testing cases. Seven optional XCTest cases were skipped. The focused run passed 28 cases with no skips.

## Startup spot check

The repository's native launch probe alternated signed 610 and 611 copies with isolated helpers and the same three workspaces. Each row has three measured launches per build after a warm-up. The Swift suite was active on the host. The recorded workspace access times below describe fresh processes with warm OS caches, in milliseconds from spawn.

| Workspace | 610 median and range | 611 median and range |
| --- | ---: | ---: |
| Empty | 610 (556–661) | 602 (556–665) |
| 28 saved files | 639 (607–848) | 634 (584–678) |
| 16,800 saved files | 684 (644–718) | 702 (688–801) |

The ranges overlap in all three cases. The samples are too small and noisy to establish a startup change. The probe verified fixture fingerprints and helper exit on each launch.

The retained search covers only apps found within its checked installer scope. Other installation roots and volumes, additional shared-file discovery and full production-window acceptance remain open.

Cleanup removed 1,840,562,176 allocated bytes of build scratch, fixtures, and captures. Both prepared comparison apps were preserved.
