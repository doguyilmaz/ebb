# Keep a Homebrew result attached to the package that produced it

An updated package can leave the Updates list once its new installed version is verified. Build **0.8.527 /773** kept that result text when the next package was reviewed, but replaced the status target with the package being prepared. Closing the next review could leave the old outcome visible with no return link, or with a link bound to the new package.

Build **0.8.528 /774** gives the preparatory progress to the package being checked and restores the previous settled status when the new review is ready. Its title, package, result detail, and unread state come from the same operation. The new review still opens with the newly checked package. A failed or cancelled preparation retains its own explanation. A successful retry restores the earlier outcome, while an acknowledgement made during preparation survives the return.

## Mounted verification

The 900 × 704 point fixture updates the first formula, leaves it outside the Updates filter, then selects and closes a review for a second formula. The old source fails six checks in each appearance. The new source retains the separate second-package inspector, shows the completed first package in the status, and restores its exact verified version through the status action. The native list keeps its frame. The fixture observes only one executed package command.

The state fixture also exercises an unread outcome, a failed preparation, a successful retry and acknowledgement before completion. No fixture operates against the host Homebrew installations. The captures show mounted AppKit output and do not measure physical frame timing or VoiceOver speech.

[Before and after captures](../../dist/native/Comparisons/773-774/homebrew.html).

## Regression coverage

The Homebrew and Apps Updates selection passed 57 XCTest and 61 Swift Testing cases, including the owned-process lifecycle tests. The complete serial Swift Testing run passed 366 cases. Both prepared app bundles passed strict local signature verification. The 774 helper passed seven packaged checks covering bound storage, review, duplicates and source recovery. [Verification record](../../dist/native/Comparisons/773-774/verification.json).
