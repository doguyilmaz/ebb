# See what the Trash review covers

Build **0.8.319 / 565** exposes the checked top-level Trash items through **Review contents**. A folder row represents that folder and its contents. The panel keeps the exact Trash location and existing warnings visible, lists the entries that stay with their reason and provides search for longer lists. An earlier service that does not send the new scope can still open the standard Details panel.

| Before | After | User impact |
| --- | --- | --- |
| The permanent Trash action showed a location and a checked item count. | The detail panel names the recorded folders and files. | The user can check the contents before approving. |
| Protected descendants could be reported after execution. | Their parent branches appear under Staying in Trash with the protection reason recorded at review. | A subsequent settings change cannot expand this plan to remove a branch shown as staying. |
| An external Trash could appear as its user ID in the list. | The row uses the volume-specific Trash title and retains the exact location. | The user can distinguish similarly named Trash locations. |

On an owned APFS Trash with 10,000 direct child files, the first scope implementation averaged 1,420 ms per plan and about 325 MiB of Go allocations. Sharing protection-rule preparation and common ancestor reads brought the final five-iteration run to 69 ms and about 13 MiB of allocations per plan. The final implementation averaged 121 ms in a run that overlapped the Swift suite. The samples cover warm local preparation with no configured protection globs and report total allocations over a plan.

## Verification

- The mounted native review shows the Trash title and **Review contents** button. Both appearances show the exact location, the two headings, named items and the protected branch's reason. A filtered render shows the matching installer and omits the protected branch that does not match.
- The full Swift run passed 977 XCTest and 307 Swift Testing cases, with seven optional XCTest cases skipped.
- The signed 565 helper used an owned bound APFS source. The scope response correctly named the protected branch and the installer. Discard kept the installer bytes, a new descendant invalidated the next review, and the final review deleted the installer while retaining the protected branch after its setting was removed. The bound-source replacement and recovery smoke test also passed.
- The Go suite passed across 30 tested packages. Targeted Guard and Trash tests passed under the race detector. The data-volume alias test reached the native firmlink fixture and confirmed that planning uses the same displayed path for protection checks as execution.
- The package passed strict signature verification. The recorded 564 desktop binary, helper and property-list hashes still match.

The result panel still summarizes a partial Trash emptying at the folder level. The receipt includes the reason a reviewed branch was kept.
