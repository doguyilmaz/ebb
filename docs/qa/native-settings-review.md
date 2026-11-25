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
