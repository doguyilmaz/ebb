# Find Homebrew updates by readiness

Build **0.8.321 / 567** gives Homebrew three visible update scopes. **Reported** includes the existing reported update list. **Reviewable** shows packages eligible to start a review. **Needs attention** keeps the reported updates whose current metadata blocks that review, with their reason in the row and inspector. Installed, command-line and cask views remain in the package picker.

| Before | After | User impact |
| --- | --- | --- |
| Reported updates with different prerequisites used the same list. | The native scope buttons show counts and switch the list while retaining the search and explicit package selection. | The user can find reviewable packages and return to a held package. |
| Availability and status used independent display logic. | The same eligibility calculation supplies the review gate and the hold reason. | The pinned package's next step is visible beside Manage, and missing cask evidence remains actionable. |
| The package count and filter occupied a separate toolbar line. | Search and the package picker share a row. The table footer shows displayed and installed counts. | The scope controls each have a clear label, with stable native table geometry during inventory and update states. |

Counts describe the last inventory read. They stay in place during work and update when the next inventory is verified. All package changes still go through the existing review and runtime checks.

## Verification

- A 5,002-package fixture exercised the scopes, search, the retained inspector, and return to all installed packages. Pinned formulae, disabled formulae, and casks with incomplete evidence remained reachable. Existing runtime tests exercised cask checksums, installation identity, cancellation, and restricted operations.
- The mounted native list remained 345 × 356 points at both tested window widths and in both appearances across 52 states. Fewer than 15 package cells were mounted per view. Rendered text checks verified all three complete scope names at minimum width. The live fixture exposed a clipped label in the first layout, which the final render fixes by giving the longer label more space.
- In the isolated native Homebrew fixture, **Reported** showed two packages. **Needs attention** showed the pinned formula and its Manage guidance. Selecting it explicitly and switching to **Reviewable** retained the inspector and offered **Show in list**. The other package was reviewed and updated in the fixture. The counts stayed at 2 reported, 1 reviewable, and 1 needs attention during execution and verification. After the checked 2.0.0 inventory arrived, the counts were 1, 0, and 1 with the updated package's inspector still visible.
- The focused run passed 56 XCTest and 39 Swift Testing cases. The live harness exercised injected Homebrew responses. Actual package installation, custom prefixes and physical frame pacing remain outside this check.
- The full macOS Swift run passed 978 XCTest and 308 Swift Testing cases. XCTest recorded seven opt-in skips and no failures.
- Strict code signing verification passed for the app and its embedded helper. The packaged helper passed the bound scan smoke check, including refusing a replaced folder and recovering after an explicit fresh selection. Checksums for build 566's app executable, helper and Info.plist matched the checkpoint.
