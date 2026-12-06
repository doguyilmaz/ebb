# Pick a custom sync folder with cleanup protection

Build **0.8.499 /745** adds **Choose synced folder…** to the storage picker on connections that support bound scans and coordinated protection saves. This works for a user-selected local sync folder regardless of its name. The Finder panel asks the user to **Protect and scan**. ebb verifies the location, saves and confirms a literal folder rule, then starts the bound scan. The regular folder chooser keeps its optional protection checkbox.

The rule can be seen under **Settings → Protection**. It also applies when scanning a parent location or preparing a direct review of a file in the protected folder. The picker binds the action to the current helper connection. If the save or identity check fails, the protected scan stops before admission.

MEGA Desktop synchronizes folders between a computer and MEGA Cloud Drive. This feature uses the local folder selected by the user. It has no provider account or provider-specific database dependency. [MEGA Desktop](https://github.com/meganz/MEGAsync) describes local synchronization. File Provider may hold metadata without downloading a file's contents. [Apple File Provider documentation](https://developer.apple.com/documentation/FileProvider/synchronizing-the-file-provider-extension).

## Compare builds 744 and 745

Open **Storage → Choose a scan location**. In 745 the synced-folder action is visible beside the regular folder action. Choose a local test folder and read the **Protect and scan** prompt. After the scan, open a file in Browse and verify **Kept · Folder rule**, then look up the rule under **Settings → Protection**.

## Verification

Thirty XCTest and 22 Swift Testing cases passed. The mounted 740 × 548 point sheet keeps all four footer controls in view in both appearances. The command tests cover helper replacement, missing capability, conflicting settings, an unconfirmed save and an active cleanup lease. [Open the comparison and captures](../../dist/native/Comparisons/744-745/storage.html).

An isolated helper replay used a sync folder named `Studio [Sync]` and a neighboring folder named `Studio [Sync] archive`. The escaped rule protected exactly the selected folder. The selected scan found one file, and a broader scan found both. The subsequent plan kept the file in the protected folder and proposed Trash for the neighboring file. The replay only prepared the plan and checked both file hashes. It uses generated local data, with no provider account.

Both signed helpers produced the same results. Build 745 also passed strict signature verification and the six packaged selected-location checks for scan, rescan, replaced folders, recovery and exact duplicates. [Paired helper replay](../../dist/native/Comparisons/744-745/protected-scan.json).
