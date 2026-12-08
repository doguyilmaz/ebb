# From a cleanup result to its history

Build **0.8.341 / 587** connects the result to its saved cleanup records. The shortcut opens **This cleanup** and selects a receipt. A restorable item still takes priority for the existing **Open Removed files** shortcut. With no restorable item, **Open cleanup history** selects a recorded remainder, another outcome that needs attention, or the newest saved outcome. Unrelated records and receipts reported as unsaved are excluded from the shortcut. **All history** restores the earlier search, filter, selection and scroll position.

Failed and refused rows keep the outcome and reason visible. Their earlier estimate appears as **Reviewed size** in the inspector. The history search accepts the recorded remainder path, and Finder can reveal it through either the inspector or the native row menu. Neither action retries a cleanup.

## Verification

- The isolated desktop walkthrough opened an earlier remainder by its recorded suffix, then chose a single fixture file from Storage and Browse. After the unapproved review was open, the fixture replaced its exact target. The helper refused the change. **Open cleanup history** selected the one refused receipt, and **All history** returned to the earlier query and selected remainder. The original, replacement, unrelated file and earlier remainder all retained their original fixture bytes. The helper ended with no pending review.
- Repeating the refusal with the final signed build verified that the result and history tables show a dash for the kept item. The inspector shows the earlier 7.9 MB estimate as **Reviewed size** and keeps the refusal reason visible.
- State tests cover permanent completion, recorded remainder selection, exclusion of unrelated and unsaved records, and preservation of the prior history view. Mounted tests cover stable geometry in both appearances at the minimum width, bringing a below-fold receipt into view once, and rejecting a menu action left open across a search change.
- The signed helper passed its bound-scan checks and the separate owned-fixture Trash and Undo checks.
- The first full run passed 997 XCTest cases and 315 Swift Testing cases, with seven fixture-dependent skips. The final presentation run had a single failing test expectation for the system-localized size label, with 996 other XCTest and 315 Swift Testing cases passing. The test now uses the same system formatter to verify the reviewed byte count. The corrected focused run passed all 29 cases. The signed app was already built from the final presentation code.

The foreground walkthrough exercises a refused Trash action. A successful permanent removal is covered at the history-selection boundary. Spoken VoiceOver ordering and frame pacing remain unmeasured.
