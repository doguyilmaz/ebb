# Clean up action summary

Build **0.8.602 / 848** links the Clean up summary to the list by the consequence of each finding. The list stays next to the summary and its review action remains available in the footer.

| Build 847 | Build 848 |
| --- | --- |
| Permanent deletion, Trash, protected items, and guidance shared one row group. | **Proposed actions** shows changes that can be reviewed. **Stays in place** groups findings excluded from a cleanup review. |
| Action names had to carry the consequence on their own. | An explanation accompanies each action. Trash still uses disk space and ebb cannot undo tools or permanent deletion. |
| The reviewable count sat on top of all rows. | The ring covers all findings in the summary, its caption counts the reviewable items, and a separate note calls out protected locations inside those items. |

The buttons filter the existing list by action. The checkmarks carry across filters and the review still verifies the files and actions before it can be confirmed.

The 1112 × 704 mounted workspace renders all seven outcome types, including the last caption above the fixed footer, in light and dark. The two groups, permanent-deletion priority, protected locations within a reviewable finding, and the retained checked scope are also tested. In the full focused run, 54 XCTest and 51 Swift Testing cases passed. The OCR assertion for the Select label accounts for half a point of rounding in the existing edge measurement.

The signed release app ran on the same four-file sandbox as build 847. Filtering to **Kept in place** showed the protected file without a selection checkbox and with review disabled. **Move to Trash** showed the one installer. The package's helper recorded exactly that path and action in an unapproved review with no operations. The native result, Removed files and Put back returned the installer to its original location. Its inode, modification time and SHA-256 matched, as did the three untouched fixture files throughout. Back to Clean up kept the action filter and the completed item was unchecked.

Strict bundle signature verification and all seven packaged helper checks passed, including exact mixed-review discard and retained saved scan on a replaced location. The foreground replay used dark appearance, synthetic input and an isolated local folder. Frame pacing, physical input and spoken VoiceOver remain unverified here.

[847–848 comparison](../../dist/native/Comparisons/847-848/comparison.html) · [Packaged helper checks](../../dist/native/Comparisons/847-848/helper-checks.txt)
