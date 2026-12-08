# Keep the restored item visible in Removed files

In **0.8.520 /766**, putting back the only item under **Can put back** completed the operation and restored the original file. The filter then showed **No matching records** and the inspector showed **Select an item**. The user lost the restore confirmation, original location and **Show file** action at the point when they needed them.

In **0.8.521 /767**, successful **Put back** follows the still-selected receipt into **Restored**. The same inspection stays open with its original location and **Show file**. The existing search and **This cleanup** scope carry through. The native table reveals the selected row using the same mechanism as a cleanup-result handoff. A later receipt choice, filter change or workspace visit stays in control when an older request completes. A refused restore keeps the recovery action and displays the error on that receipt.

## Verification

- Both strictly verified local packages ran against fresh, separate sandbox homes. After a first scan, each desktop moved only the generated **Review Copy.mov** to the owned Trash and opened its scoped record. Build 766 lost the receipt when the restore completed under **Can put back**.
- On 767, an owned replacement at the original path caused a refusal. The filter and original receipt stayed selected, the inspector showed the refusal and the action stayed available. The replacement retained its inode and contents, and history still held only the successful Trash operation. Removing that test replacement and trying again restored the original file. The same scoped receipt stayed selected under **Restored**, with its original path, success text and **Show file** action.
- The candidate helper reported three scanned files initially, two after Trash and three after Put back. The restored byte total equaled the first scan. Each run preserved the original three inodes and content digests after shutdown.
- The held-request regression lets history receive the matching Undo receipt before the restore response. It confirms the original row is still presented after the request, with its search and cleanup scope unchanged. Separate cases cover changes to the selected receipt, filter and workspace visit. The focused run passed 40 XCTest and 41 Swift Testing cases.
- The full serial Swift run recorded 1,197 XCTest entries with seven opt-in skips and zero failures. All 365 Swift Testing cases passed. Four Go tests also passed, covering exact Trash and Undo, rejection after Trash-name reuse and scan refresh with a failed receipt write.

The desktop fixture exercises a local folder and checks that **Show file** appears. Finder navigation, spoken VoiceOver and frame pacing remain open.

[Verification results for 766 and 767](../../dist/native/Comparisons/766-767/verification.json).
