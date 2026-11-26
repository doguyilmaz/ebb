# Incomplete cleanup history

Build **0.8.337 / 583** shows the recorded remainder of incomplete permanent cleanup in the macOS result and Activity inspector. The path is selectable, and Finder can open it from the receipt. Once a remainder is found, its exact path can go through a separate Trash review.

Four older cache remainders matched permission failures in the actual operation history. Some earlier remainders had themselves been attempted again by a later cleanup. The history reader recognizes the exact older `RemoveAll` staging-name error and recovers the path without rewriting the old record. A permanent review keeps locations with a staging name, including descendants, while an explicit Trash review still applies the ordinary protections and confirmation.

The engine records a compact intent before moving the reviewed item. On an interrupted operation, history can recover the remaining location after checking its filesystem identity and acquiring the cleanup lease. A previously saved terminal receipt takes precedence. History does not retry the removal or move the remaining entry. During an ordinary failure, the engine tries to return the remainder to its original location only if that name is available. Intent publication covers helper termination. A machine losing power before data reaches storage remains outside that guarantee.

## Verification

- Go fixtures cover the original entry still present, a verified staged entry, a missing entry, a saved terminal receipt, an interrupted history write, active-operation lease ownership, the older receipt format, and a new explicitly approved Trash review. An existing read-only folder fixture still puts its remaining contents back at the original path.
- The signed helper reopened an isolated workspace with an incomplete history write twice and returned exactly one interrupted receipt and the matching older receipt, each with its exact remaining location. Neither payload changed. The package also passed strict signature and bound-scan checks. Build 582's executable and helper hashes matched.
- Mounted macOS views verified the error, the remaining location, and the Finder action in both appearances. The History inspector distinguishes the recorded and original locations and offers no in-app permanent-delete Undo. The full Swift run passed 993 XCTest cases and 311 Swift Testing cases, with seven XCTest skips. Finder was not driven on personal cache contents.
- The web client passed type checking and 91 tests.

## Scoped performance check

The Apple M2 Pro workload used three paired runs of 150 normal executions, with eight 4 KiB files in one reviewed cache directory per execution. File preparation and review creation were outside the timer. The final implementation measured **1.25–1.59 ms per item**, with a median of **1.30 ms**. Build 582 source measured **1.08–1.90 ms**, with a median of **1.11 ms**. The ranges overlapped. This workload measures small fixture directories on local storage and makes no claim about large directory trees or other filesystems.
