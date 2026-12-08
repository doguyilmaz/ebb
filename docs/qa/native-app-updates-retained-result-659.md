# Keep the updated app open in Apps

| Before | After |
| --- | --- |
| A verified update could remove the selected app from Updates and close its inspector. | The same Homebrew installation keeps the exact app open with the verified version, even when the current search has no matches. |
| While looking at another app, the user could see progress without a direct route back to the updated app. | **View app** opens the operation’s inspector with the active filter. **Show in list** switches to **All managed apps** and reveals the exact row. |
| A different Homebrew installation could reuse the prior selection and scroll position. | A change of installation resets the selection and list position. Review requires the exact app record from a current inventory. |

Search and filter share one row. At both tested window widths the list has a fixed 398-point viewport through startup, loading and operation phases. The outside-results state keeps the app and its verified version visible. [Light appearance](images/app-updates-retained-659-light.png) and [dark appearance](images/app-updates-retained-659-dark.png).

## Verification

- Two regression checks failed on 657. The inspected record disappeared after verification, and switching installations kept the previous list context. They pass on 659 with the stale-review and mounted continuity checks. The focused run passed 54 XCTest and 53 Swift Testing cases. It covered 900- and 1112-point mounts in light and dark. An intermediate build left 384 points for the list and failed its existing viewport floor. The final layout restored 398 points.
- The isolated [Apps Updates replay](../../macos/InteractionFixtures/Homebrew/qa-app-updates-retain-result.yaml) passed twice, with 24 steps per pass. It reviewed the Aurora cask, checked setup and verification while inspecting Boreal, found Aurora’s verified result via **View app**, then revealed it via **Show in list**. Its launch starts the Homebrew interaction fixture with `-EbbQAAppUpdates YES`. The fixture supplies the casks and results in memory.
- Prepared 659 passed strict deep signature verification and all five packaged bound-scan checks. Prepared 657 also passed strict deep signature verification.
- The full Swift suite passed 1,072 XCTest and 331 Swift Testing cases, with seven optional XCTest skips.

The replay used fixture packages. Real cask changes, sustained load, physical presentation timing and whole-app allocation lifetime remain open.
