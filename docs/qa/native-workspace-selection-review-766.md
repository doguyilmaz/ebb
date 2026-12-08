# Keep a preparation tied to the checked workspace selection

In **0.8.519 /765**, an isolated first scan opened **Studio Archive → Project Deliveries** in Browse. The packaged helper prepared **Review Copy.mov** while the test relay held its response. Clearing the checkbox took effect in Browse, but releasing the response still opened the old Move to Trash review. The acknowledgement was unchecked and no file action was executed. Storage also showed a single selected total without naming the source beside its review button.

**0.8.520 /766** checks the original selection generation, workspace visit, presented pane and selected suggestion read before accepting the response. This applies to the Storage card, the Browse footer and the shared status bar. If the draft changes, the app discards the earlier review through the originating connection and suppresses it in this session if the discard fails. Changing a filter keeps the draft eligible when the checked items and source read still match.

Storage shows the checked Browse items and suggestions beside the total. **All suggestions** sits in the card heading and opens the separate list. The primary review covers the checked draft.

## Verification

- A held-response fixture covers clearing and recreating the exact selection across Storage, Browse and Clean up. A same-scan suggestion reread and a return to the original workspace retire the original request. The failed-discard case confirms that an older review stays out of the queue and cannot be reopened in the same session. A filter change retains a current mixed selection.
- The earlier 766 layout placed **All suggestions** beside the selected source counts. The compact layout test could not read the last count with 12,500 checked Browse items and one suggestion. Moving the link to the heading freed the count row. The final test reads both counts at the supported window sizes in light and dark and verifies the positions of the card and its primary actions. The focused selection passed 59 XCTest cases.
- The final locally signed 766 app ran the same first scan and Browse route. The helper discarded the original plan and the review stayed closed. The file stayed unchecked and the same Browse folder stayed open. Selecting **Final Delivery.mov** next gave an exact one-file Trash review from both Storage and the status bar in Clean up. The confirmation required acknowledgement. Each discard kept the current draft. The three generated files kept their fingerprints, and the helper reported zero pending reviews and zero operations before shutdown.
- The bundled helper passed seven scan, location, duplicate and review checks, including mixed Trash and permanent actions and byte preservation after discard. The bundle passed strict, deep local signature verification.
- The final serial Swift run completed 1,197 XCTest entries with seven opt-in skips and zero failures. All 364 Swift Testing cases passed.

The live journey uses one window and a local folder. Wider first-use design acceptance, VoiceOver and display presentation timing remain open.

[Verification results for 765 and 766](../../dist/native/Comparisons/765-766/verification.json).
