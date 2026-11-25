# Native decision journeys

Build 452 separates app reset review from the checked removal draft, shows recoverable estimates only for extra copies, and describes completed cleanup using the operation receipts. Build 453 opens Removed files directly from the result when the receipt supports a restore. Finder remains the recovery route for a completed Trash action without a usable receipt.

## What was exercised

- A fresh scan of the owned SampleDisk fixture opened the storage map. Apps inspected Sketchpad and found its bundle, a cache, a container and a preference file. Unchecking Preferences and filtering to the app left three checked locations, two outside the view. Reset prepared a separate three-item data review with the bundle excluded. Discarding it returned to the same draft.
- Compare showed a logical size for each matching file and a recoverable estimate only for the other copy. Changing the keeper switched the estimate in the preview and the copies list. Review showed the exact extra path and the disabled Trash action until acknowledgement. A completed Trash action showed its outcome and completed item size. The user could put the extra copy back through Removed files.
- Mounted tests cover light and dark, 1112- and 1292-point workspaces, long multilingual names, empty allocation, recorded dates and native cell reuse. Existing tests cover protected and shared Apps locations and the refusal and cancellation paths for cleanup.
- Build 452 passed 850 XCTest cases with seven opt-in skips and all 266 Swift Testing cases. Build 453 passed the focused review and receipt suites. The packaged 452 helper passed isolated app inspection/reset/removal, ownership revalidation, byte-for-byte undo, saved review, partial completion and receipt-history checks.
- Fresh Argent recordings and replay covered the 452 sequence and the 453 direct route. The 66- and 62-step sequences passed without replay failures. The original 22 fixture files were checked by SHA-256 after restoration.

## Workspace review

The live review used the default native window with synthetic data. Opening a workspace establishes its entry state. The last column identifies the behavior that still needs a dedicated user journey.

| Workspace | What people need to decide | Next verification |
| --- | --- | --- |
| Storage | Which location is shown and where to start | Repeat first scan, stop and retry from a slow or lost source. Check the exact saved root and full opening composition at minimum size. |
| Browse | Which folder is large and how to get back | Follow the same long-name branch through Rings, Blocks and Columns, synchronize the list with hover and return to the parent during a delayed response. |
| Clean up | Which items are selected and what each action does | Repeat a mixed Trash and permanent review after filtering or a failed refresh. Verify only the intended selection reaches the review. |
| Apps | Whether the app itself, its data or neither should go | Verify keyboard and VoiceOver movement between the selection, kept locations and check notes. Exercise a live evidence change as an installed app updates. |
| Duplicates | Which copy to keep and what space the extras represent | Give earlier and unsupported previews a useful comparison surface. Preserve name, location and date and offer one clear route to refresh eligible previews. Test similar image and PDF comparison separately. |
| Insights | Why an owner or category accounts for that space | Carry the chosen relationship into Browse or the relevant app. Check selected and unmeasured categories in dense flows. |
| Homebrew | What will update, what is in use and how far it got | The live fixture opened the disconnected/inventory state. Verify real package updates in an owned prefix, including partial results, failures and return from another page. |
| History | Which two scans are comparable and what changed | The first-scan state asks for another scan. Check different roots and exact folder navigation from a multi-scan comparison. |
| Removed files | Which action actually happened and what can be put back | The direct handoff and exact restore were exercised. Check prior filters, multiple affected items, missing Trash objects and a destination collision. |
| System activity | What resource is under pressure and how current the figures are | Check that CPU samples, unavailable rates and frame costs remain distinguishable under normal and heavy load. |
| Maintenance | What a preview refresh or Spotlight reread touches | Verify the chosen-folder review, cancel and outcome using fixtures, including delayed and failed tool responses. |
| Background helpers | Which app owns an item and the effect of pause or resume | Verify the exact plist, a competing or ambiguous owner and a partial multi-step action while keeping the user in the same detail. |
| Settings | Where scope, exclusions and permissions take effect | Verify pending versus saved settings, external sources, protected paths and a failed Save without changing the visible form or discarding edits. |
| Quick actions and search | Which action reaches the task with the fewest steps | Check first-choice relevance, keyboard discovery and the extra context needed before shortcut-driven file changes. |

This review establishes scoped decisions and outcomes. Physical display-frame timing, VoiceOver speech, cloud providers, external storage, and whole-app resource and lifetime measurements remain open.

## Paired copy presentation

Build 455 gives exact copies the same one-surface hierarchy as Browse. Both file identities have equal geometry and the selected side’s tide line matches the selected match and keeper control. Filename, closest folder and date have separate aligned lines. The savings estimate remains on the extra only. Verified preview formats keep their image and PDF controls. Earlier results show one shared reminder to use the search control to renew preview evidence.

The 1112-point renders use long real-world path shapes and mixed-script names. The filename has the full available width and the location preserves the last folder when truncated. [Light appearance](images/duplicates-455-light.png), [dark appearance](images/duplicates-455-dark.png).

The 24-step live replay opened a saved scan, ran the exact search, changed the keeper and switched between Groups and Compare. The keeper, comparison and All copies labels had the same on-screen bounds before and after the keeper change. The 22 authored files matched their hash baselines. The focused Swift run executed 123 XCTest cases with one opt-in skip and 10 Swift Testing cases and had no failures. The live run uses the current debug UI and signed package helper.

## Keeper switch and review scope

Build **0.8.218 /464** keeps the previous keeper in view when the compared extra becomes the keeper. Focusing the already kept row leaves the companion in place. A Compared marker identifies the right-hand file in All copies independently of keyboard focus. The review button names the number of extras in the match, including those outside the pair. Compare and Groups use the same outlined panel as Browse.

Before the fix, a three-copy regression chose a different companion and recreated both native image viewports. The mounted regression now checks both viewport identities, role changes, retained magnification and the Compared marker. Preview view identity includes the recorded file stamp and result, so a changed file receives a fresh view. The 1112- and 1292-point layouts verify the role marker, review scope, aligned metadata and actual visible copy rows in both appearances.

The native fixture used Debug Swift UI and the signed 464 helper. On the generated SampleDisk, the retained zoom read 1.5× after Originals became the keeper and Copies moved to the other side. The helper returned one unapproved review with exactly Archive/Harbor.png and Copies/Harbor.png. Discard emptied the review queue. All five files matched their initial hashes and the saved disk scan ID was unchanged.

The first replay assumed a fresh search even though the helper reopened a saved result. The recorded Search again flow passed all 33 actions and checks in three final runs. Two runs reported localized motion while waiting for the review sheet to settle. The exact review rows and discard checks passed in each run. Physical frame timing and the earlier broad/reference paint investigation remain open. The full Swift suite passed 852 XCTest and 267 Swift Testing cases, with seven opt-in skips. The 463 and 464 app signatures verified. Idle builds and fixtures released 1.40 GiB.

## App review evidence

Build 457 gives kept locations and check notes a place beside the current selection, estimate and review action. The two evidence links open the corresponding view in the same pane. Returning preserves the selection and native file list. Two locations with the same group name show distinct parent folders and retain their individually inspectable full paths.

The mounted dark workspace at 610 × 540 points exercised a long mixed-script name, a separate data-only draft, a rejected review with HTTP 409, a failed recheck with HTTP 503, and a successful recheck. The native outline and its bounds stayed constant. The failed recheck kept the previous rows and selections visible, disabled editing and preparation, and explained how to retry. The successful recheck restored eligibility with the same draft. The full macOS run passed 845 XCTest cases and 266 Swift Testing cases, with seven opt-in XCTest skips.

Two 26-step Argent replays with 20 hard checks each passed using a signed debug app and the preceding checkpoint’s helper. The isolated fixture entered Apps, unchecked the app bundle, opened the two kept locations, read a declared group reason and returned to the same two-item data-only draft. In a separate live check, temporarily removing the fixture’s app from the catalogue retired its review surface. Returning the bundle restored the app and its checked data-only draft. All eight authored files matched their SHA-256 baselines. The exact prepared 457 helper separately passed isolated inspection, review, reset, removal and undo checks.

The transient HTTP failure was exercised in the mounted test. Live keyboard and VoiceOver traversal, physical display-frame timing and a real app update changing its evidence remain open.

## Apps workspace and review ownership

Build **0.8.222 /468** uses the same inset frame as Storage, Browse and Clean up across the Apps workspace. The installed-app identity shows the version and enclosing folder. Live inspection shows the time of the current or previous check. The Library shows when the inspected app is outside the search results and gives it a Clear search action. Both the live and disk-scan profiles use the same decision footer.

| Before | After | Why |
| --- | --- | --- |
| Full-width surfaces and separate footer implementations | Shared workspace outline and one decision footer with the proposed scope, selection and kept evidence | The decision is read in the same place and order in both library sources. |
| The current app could disappear from the results while its file review remained visible | A notice in the existing library footer and a search reset that reveals the same app | Searching does not replace the open app or lose its draft. |
| Review preparation could finish after the person opened a different app | The review checks its library entry, service and live inspection after the capability read and after the plan response | An earlier response cannot open a sheet over the newly selected app. |

Mounted light and dark layouts at the declared workspace minimum and the 610-point inspector stress width cover long names, both library sources, filtered and empty searches, earlier results, and steady outline and footer bounds. [Build 467 library](images/apps467-library-light.png), [build 468 library](images/apps468-library-light.png), [build 468 filtered library](images/apps468-hidden-current-dark.png).

The regression held the capability response, then used a separate test case to hold a successful or failed plan response. Switching apps during the capability read prevents the plan request. A returned private review is discarded by its originating service. A late error does not appear over the other app. The full Swift run passed 859 XCTest and 267 Swift Testing cases with seven opt-in skips.

Foreground QA used the 468 Swift sources and the exact packaged helper with two fixture apps and no saved disk scan. Two replays passed with 44 verified steps each. The journey searched for the other app, revealed the still-open Sketchpad, unchecked its bundle, opened the two kept locations and returned to the same selection. The service returned an unapproved review with exactly the Sketchpad cache and preference file as Trash actions. The app and shared paths stayed out of the plan. The acknowledgment was unchecked and the confirmation was disabled. Discard, a switch to the second app and the return to Sketchpad preserved the two-item data draft. The isolated helper ended with zero operations and pending reviews, and all 10 authored files matched their hashes.

The signed package separately passed installed app inspection, review, Reset, removal and Undo on an owned fixture. The 467 app, helper and version metadata matched their previous hashes. The isolated app closed and 1.43 GiB of owned temporary outputs were removed. Whole-app frame timing, VoiceOver speech and the remaining reference coverage are open.
