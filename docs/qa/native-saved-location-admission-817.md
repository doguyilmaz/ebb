# Keep recorded reviews in place while their scan location is verified

Build **0.8.571 / 817** shows **Checking scan location** in an open bound review until the identity check returns. The list, checkbox state and sheet geometry remain in place. Approval and execution both check the current state, including between the two requests. The same gate pauses new saved-location scans, new saved-file reviews, live Finder actions and additions to the saved-file selection while its check is pending. With the same identity confirmed, the recorded review becomes actionable again. A measured disconnect still clears its acknowledgement.

An empty identity, mismatched response path or transient service failure means **Couldn’t verify the scan location**. Earlier measured diagnoses remain visible if a later check cannot verify them. A reply about another disk at the same path is still a changed location. These cases preserve the recorded scan and checked paths. Proceeding after an inconclusive check requires a successful check or a different explicitly chosen location.

## Signed foreground comparison

Builds 816 and 817 each used a 192 MiB APFS disk image with two authored files. A bound scan and one exact Trash review were prepared with the packaged helper in an isolated profile. After Finder became active the test paused that helper and returned to ebb. The 816 review kept **Move 1 item to Trash** enabled. In 817, **Original.txt** and its proposed action remained visible and the confirmation action was disabled. Resuming the helper restored the action in 817 following identity verification.

The test then detached the image with macOS and remounted the original at the same location. Both builds kept the review visible and required a fresh acknowledgement after reconnect. The sheet bounds matched at every observed stage. The review was discarded, no file operation was recorded, and both fixture files and both saved scan files matched their original fingerprints.

The held-response regression covers an earlier successful approval followed by a new verification before execution. It asserts that the native store sends only the approval, retains the review and selection, and clears the temporary block after the matching proof. Startup cases cover a mismatched identity, an unexpected returned path, an empty identity and unavailable service responses. The activation test keeps a recorded selection while rejecting a new scan, review or added path with the verification still pending.

All 105 focused XCTest and 87 focused Swift Testing cases passed. The full suite reported 1,245 XCTest cases with eight conditional skips and zero failures. All 374 Swift Testing cases passed. Seven packaged-helper checks passed, including identity replacement and recovery, read/review scope, and preserving earlier duplicate results. Both comparison bundles passed strict local signature verification. The disk image replay covers macOS mount notifications. Physical removable media and signed-in cloud providers remain separate checks.

[Foreground comparison](../../dist/native/Comparisons/816-817/comparison.html) · [Verification data](../../dist/native/Comparisons/816-817/foreground.json) · [Swift results](../../dist/native/Comparisons/816-817/swift-verification.txt) · [Packaged helper](../../dist/native/Comparisons/816-817/helper-checks.txt)
