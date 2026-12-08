# Guarded review of binary LaunchAgent leftovers

Prepared **0.8.177 /423** from `e7eb1ed`. Build 422 found the configured path but kept a binary plist out of review even when the opt-in watcher could verify the app and the current registration reader reported the label absent. The owned binary fixture reproduced this refusal before the change.

The watcher now verifies eligible binary definitions while the app is still installed. The definition must name an executable inside the exact bundle and have a matching label, a simple GUI invocation, and distinct supported top-level keys. Foundation reads the values. The original dictionary key references are checked independently so that a decoded dictionary cannot hide duplicate keys. An unreadable or ambiguous binary definition leaves label coverage incomplete. [Core Foundation binary property list format](https://github.com/apple-oss-distributions/CF/blob/main/ForFoundationOnly.h).

After removal, review requires the same file and bytes, a private user-owned plist and parent, complete label checks, a fresh absent-app check and a confirmed unregistered service label. The existing executor checks those conditions again immediately before moving the reviewed file. The row starts unchecked and is excluded from cache selection. Approval moves the plist to Trash and Undo restores it. The historical path issues no service-stop commands. Installed-app service-stop handling still requires its separately verified invocation. Shared and managed definitions remain available as kept evidence under their original rules.

Fifteen binary cases cover explicit approval, byte-exact Undo, uncertain or active registration, competing labels, duplicate dictionary keys, other session directives, changed file identity, a just-written plist, another app copy arriving within a batch, writable permissions and ACLs. The approved review performs no service mutation in the owned fixtures.

## Packaged validation

All 30 Go packages passed. The focused race run passed 38 top-level tests across five packages, including the 15 binary cases, and vet passed in those packages. Twenty-one focused Swift tests passed. The opt-in native-store test ran separately against the exact packaged helper and passed.

The packaged helper preserved the binary definitions when the sandbox could not verify live registration. The native store surfaced the earlier check, its date and the unverified registration, kept the plist out of selection and preserved its exact bytes through a data-only Trash and Undo. The installed-app probe also passed. Positive binary Trash and Undo were verified through the Go application with an injected registration result. Foreground interaction and real launchd registration acceptance remain open.

Three packaged absent-app inspections took 373.1 to 634.7 ms, with a median of 386.4 ms. These endpoint-to-result fixture measurements include wait time and do not characterize large libraries. Strict signature and version verification passed. All 745 checked files across 149 earlier comparison bundles matched. Owned build scratch and isolated helper fixtures were removed.
