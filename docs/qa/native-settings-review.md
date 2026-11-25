# Review Settings changes

Build **0.8.214 /460** adds an in-pane review of Settings changes. It pairs saved and draft values for the scan location, worker count, file thresholds, background scanning and space reminder. Protection changes show the exact rule and whether it is being added or removed. Back and Escape return to the existing form. The category bar and Save and Discard remain in position.

| Before | After | Why |
| --- | --- | --- |
| The footer reported a draft across categories | Review changes lists the values that will change | A person can check the entire save without visiting each tab. |
| A native draft could overwrite a newer Settings change | The engine compares the saved baseline under its configuration write lease | A stale request leaves the current settings intact. |
| Failed-save details appeared in a popover | The review displays the selectable error beside the pending changes | The person can read, edit and retry in the same workspace. |

When newer settings arrive, the draft stays available for review. Update draft takes the latest saved values for fields that were left alone and retains edited values. For protections, it takes the rule additions and removals from the draft and applies them to the current list. This preserves concurrently added rules. The resulting preview shows what the user will save against the new baseline. Discard restores the current saved settings. Previously saved fractional space reminders retain their value when other fields are changed.

The native client uses machine-only `POST /api/v1/settings/compare` when the `settings-compare-v1` capability is present. A mismatch returns `settings-changed`. The regular partial Settings route resolves omitted fields and checks protection removals within the same write lease. Settings, protection commands and web-access writers from this build share that lease. Older helpers retain their existing save route. Direct file editors and earlier binaries do not participate in the write lease.

Mounted light and dark tests check the two comparison columns, long mixed-script paths, added and removed rules, validation, and the footer through saving and failure. The scan location test measures the field’s native frame and the chooser’s painted text edges through edits. Vision’s original word box moved even when the chooser ink stayed in the same place.

The isolated native app passed two consecutive 28-step Argent draft-and-discard replays. In a separate live run, the open draft added Pictures and a separate invocation of the CLI added Projects. Save reported that saved preferences had changed, retained Pictures in the draft and disabled the action until Update draft was used. The next Save retained both rules. The three owned files matched their hashes, with zero scans or file operations. VoiceOver speech and physical display-frame timing remain open.

The exact packaged helper refused a stale save and a save during another process’s config lease. `config.toml` matched its original bytes after each refusal, and a current compare save retained both fixture rules through a subsequent legacy partial write. The app inspection, reset, removal and undo smoke also passed. All 30 Go packages passed, as did the race suites for app, server and CLI. The macOS run passed 848 XCTest cases and 266 Swift Testing cases, with seven opt-in skips.

## One Settings workspace

Build **0.8.227 /473** brings the Storage and Browse panel into Settings. Category controls, form or review, and the save bar use the same frame. Save feedback distinguishes a pending engine response, an interruption, a disconnected draft, and a confirmed write. The review and the form share the same save controls.

| Previous build | Build 473 | What this helps the user do |
| --- | --- | --- |
| Category control, form cards and attached window footer | One pane with a category strip, aligned form sections and a save bar | Keep the next action in the same place between pages and during review |
| Rule list displays the underlying pattern | The list displays the folder path, and the review and editor retain the exact stored rule | Read the chosen location and check what will be saved |
| A chosen folder name was used as glob syntax | The chooser resolves its filesystem path and quotes pattern characters | Keep the chosen folder, its contents, and containers that include it |

[Scanning before](native-settings-scanning-before-dark.png) · [Scanning after](native-settings-scanning-after-dark.png)

In mounted tests, all four categories fit in the default content viewport at 1112 × 704 and 720 × 740, in light and dark. The painted edges of What stands out and Scan behavior matched at both widths. The tests measured field frames and button ink while moving from idle through invalid input, saving, failure and retry. Vision word boxes alone shifted by about two points on one unchanged label.

The native chooser resolves the selected location before encoding it. In the isolated live fixture, Foundation reported `/tmp` while the engine recorded `/private/tmp`. The first candidate allowed an ancestor in a dry-run plan. The fix makes the chooser produce the same resolved path the engine uses. The signed bundled helper refused the selected folder, its child file, and its parent in four separate dry-run plans. The neighboring file remained reviewable. Both owned files matched their original digests after planning. The desktop app holds a newly escaped rule in the draft when the connected engine lacks support. Builds used for comparison should use independent settings when exercising new protection rules.

Two consecutive Argent replays passed all 26 steps in a temporary app and engine home. They exercised Protection navigation, the system folder panel, the exact displayed path, review, Escape, save, explicit rule removal and a second save. The second replay started from the first replay’s final state. A mouse-opened review also showed the Back button without an automatic focus ring. VoiceOver speech, full keyboard traversal, live display-frame timing and allocation tracing remain open.

With 12 ordinary protection rules, five runs of the guard-only benchmark showed 11.54 µs per check before and 11.14 µs after on the M2 Pro. Both allocated 7,880 bytes across 121 allocations per check. This fixture measures synchronous path filtering. File-system probes, end-to-end planning, and UI frame timing require separate measurements.

The final source passed 864 XCTest cases and 277 Swift Testing cases, with seven opt-in skips. All 30 Go packages and the cleanup and server race tests passed. The signed release helper passed the native smoke suite for scan, approval, Trash, restore, app-data reset and duplicates in a separate fixture. The preceding app’s metadata and both executable digests matched their initial values.
