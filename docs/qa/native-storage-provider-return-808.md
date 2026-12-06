# Revalidate the selected cloud folder when ebb returns to the foreground

November 28, 2026. Signed builds **0.8.561 / 807** and **0.8.562 / 808**.

In build 807, removing the selected CloudStorage folder while Finder was active left the previous selection and the enabled Scan location button visible on returning to ebb. In build 808, returning to an open picker immediately retires a selected cloud folder or nonboot disk check. A fresh catalog and identity check complete before that location can be used. The original full root identity survives the refresh, including when the catalog reports the same device and inode. A changed or absent location needs another explicit selection.

The native location list has All, Disks and Cloud folders scopes. A scope that hides the selected row retires its prepared selection and leaves the chooser and actions in place. In the empty cloud view the custom synced-folder action remains available with its existing saved cleanup protection.

## Verification

The final run passed 38 XCTest cases and 48 Swift Testing cases, plus the Go race suites for `storage`, `walk`, and `server`. The native tests verify that an unused picker and a selected boot disk skip the activation refresh, the same folder is admitted after a fresh check, a late confirmation cannot restore a retired source, and an unchanged catalog fingerprint cannot replace the previously captured full identity. The layout suite covers the native source filter, long names, retained list scrolling, and the fixed header and footer in both appearances. [Test results](../../dist/native/Comparisons/807-808/verification.txt)

Both appearances reproduced the build 807 symptom with an owned directory under an isolated CloudStorage namespace. In each signed 808 run, Finder became active while the sheet stayed open. Returning with the same folder kept it available after verification. Replacing the directory at the same path disabled Scan location, required a new choice and accepted the replacement after an explicit click. Removing that replacement again disabled the action and displayed the empty cloud list. The 740 × 548-point sheet kept the same bounds. The two authored files and the saved scan kept their hashes and modification times.

The live check covers a local namespace and directory changes without mount events. Provider-account transitions, actual online-only files and physical detachable media remain open. [Signed comparison](../../dist/native/Comparisons/807-808/comparison.html) · [Native observations](../../dist/native/Comparisons/807-808/native-checks.json)
