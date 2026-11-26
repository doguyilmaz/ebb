# Stopping an app file check

Build **0.8.343 / 589** preserves the earlier files and draft when a person stops a recheck in Apps or Left behind. Previous check time, named locations, selection and kept-file evidence remain visible while the service responds and after the stop. The list stays read-only and a new removal review needs a fresh check. **Check again** creates a new inspection and restores only draft paths that are still eligible.

| Before | After | Why |
| --- | --- | --- |
| Stop replaced the file list with a placeholder. | The earlier result stays in the same file area. | Keep the user's reading position and show which selection was saved. |
| Stop returned to the idle state. | The status shows that the check stopped or that the service has yet to confirm it. The prior check remains labeled as earlier. | Make the outcome and the next action clear. |
| A later automatic read could restart a first check after Stop. | A stopped check on the same app waits for **Check again**. Selecting a different app starts its usual check. | Respect the user's decision to stop. |

If the service fails to confirm cancellation, its request stays tracked and a subsequent explicit check must retire that request before starting a new one on the same service. Leaving the app or retiring its observation clears the visible context through the existing lifecycle path.

## Verification

- The signed app used a local, isolated Archive Studio bundle and one cache. After a completed check, the bundle was unchecked so only the cache remained selected. Suspending the owned helper kept the recheck waiting for the earlier inspection's retirement. **Stop** kept the selected cache and unchecked app visible, labeled the previous check, and disabled the stop and review buttons while the service was suspended.
- Resuming the helper changed the status to **Check stopped · earlier results**. A manually started new check restored the data-only selection. Its unapproved review named only the fixture cache and said the app would stay installed. After discard, all four file hashes matched and the service held no review, operation or disk scan.
- Automated state checks cover a newly started recheck whose cancellation is acknowledged or unconfirmed, retry after a failed confirmation, a late start response, and suppression of automatic restart. Mounted Apps and Left behind checks cover the existing file area and read-only selections during stopping and afterward.
- The packaged helper passed a separate installed app inspection, review, reset, removal and Undo fixture. Both prepared app signatures, 588 and 589, verified.
- The full Swift run passed 1,002 XCTest cases and 317 Swift Testing cases, with seven fixture-dependent skips.

The foreground walkthrough uses an installed application with a stop that the service confirms. Service refusal and Left behind are covered by deterministic fixtures. Physical frame timing and spoken VoiceOver traversal remain open.
