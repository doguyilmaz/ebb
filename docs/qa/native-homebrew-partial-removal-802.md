# Show the installed versions after a partial Homebrew removal

Prepared build **0.8.556 / 802**.

The Homebrew command can finish and the inventory can be read successfully while the requested state remains unconfirmed. Previously the native screen discarded that inventory for pin, unpin and removal mismatches. It showed the earlier package and asked the user to verify again. The controlled partial-removal fixture reproduced this with versions `0.9.0` and `1.0.0`: Homebrew's final inventory showed only `1.0.0`, but the native inspector still displayed both.

The native workspace now publishes the successful final inventory and evaluates the requested effect against the exact reviewed package. If only a subset of the reviewed versions remains after removal, the operation strip and package show **Some versions remain**, with the exact remaining versions. Pin and unpin mismatches show the observed pin state. The result stays connected to that package, including when the user selects another row.

A fresh inventory can support a new explicit review of the remaining package. Review admission and the service's original strict operation method retain their existing checks. A failed final inventory read still requires verification before another change.

## Verification

The mounted 900 × 704 workspace uses the real `BrewService` and the production native state and views. The fixture executor supplies the before and after inventory documents. Light and dark baseline runs reproduced the stale package and redundant verification action.

Both updated runs show `1.0.0` alone, retain the package and the table frame, and expose the partial result in the operation strip. Selecting another package and returning restores the exact installed version. Preparing a new removal shows only the remaining version. Each run executes exactly one simulated mutation and reads the installed inventory exactly twice.

The focused Homebrew and Apps Updates suite passed 58 XCTest and 62 Swift Testing cases. These include the strict management API, failed reads, cancellation and owned-process lifecycle coverage. All Homebrew responses in the partial-removal test came from the injected executor.

Strict signature verification and seven packaged helper checks passed. Two isolated launches of the signed package opened the saved workspace and folder map, preserved the fixture fingerprints and shut down both helpers. These launches exercise package startup. The Homebrew behavior is verified separately in the mounted workflow.

[Before and after](../../dist/native/Comparisons/801-802/homebrew-partial-removal.html) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/801-802>)
