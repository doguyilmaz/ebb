# Reviewed LaunchAgent stops for installed apps

Prepared **0.8.164 /410**, source `e0d5358`, on `feat/native-redesign`.

The regression fixture reproduced a stop error followed by a successful Trash receipt for the same plist on the 409 source. The new review keeps LaunchAgent files unchecked by default. A selected configuration carries private evidence for the exact file, app bundle and executable. Unsupported options and files that cannot be verified as private to the current account show up in Kept. Scan-only CLI matches keep the plist for a separate Apps review.

Before Trash, the helper checks the app and file again, including competing definitions. A verified inactive service needs no stop command. For a registered service, the checked Aqua session, plist path and quoted launch invocation must agree. The service target is scoped to the current account. Trash follows only after launchd confirms absence and the app and file pass another check. A refused selected helper keeps the app and its other selected files in the same review. Receipts distinguish a stop attempt that may have changed the service. Undo puts the original plist back on disk.

## Verification

- Fifteen installed-app scenarios cover confirmed stop and Trash/Undo, inactive service, stop error, registration still present, mismatched plist/program/arguments, another domain, unsupported session/option, another same-label plist appearing at execution, a late file change, a writable plist, and successful and refused full app reviews.
- Thirty Go packages, five focused race suites, Go vet, cross-compiled Linux test targets, web typecheck and 80 web tests passed. A supplementary macOS build with CGO disabled fails in existing walk/volume code on both the prior source and this checkpoint. The packaged helper uses the supported CGO build.
- The full Swift run passed 786 XCTest tests and 246 Swift Testing tests with seven optional XCTest skips. Native evidence tests confirm that verified configurations remain individually selectable and the detail explains the registration check and Undo.
- The two read-only parsers accepted the on-host `launchctl list` and scoped `print` output for Apple's Finder and Artwork Agent. Stop outcomes were exercised through the injected launchd runner. The live checks use read-only commands.
- The exact packaged helper passed installed and absent-app inspection, stale and competing-reference refusal, reviewed Trash and byte-exact Undo in owned homes. Fourteen installed-app fixture inspections took 54–102 ms on this Mac. Both fixtures completed without a global scan and were removed after their helper exited.
- The app and bundled helper passed strict signature verification. All 680 recorded file hashes across 136 earlier comparison bundles matched. The owned verification directory was removed after its processes exited, releasing 1,739,968,512 allocated bytes.

Registered historical agents, configurations managed by macOS or other accounts, and unfamiliar registration output remain outside the verified stop path. The existing running-app guard applies to the installed bundle and its executables.
