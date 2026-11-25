# Folder rules in Settings

November 25, 2026. Prepared build **0.8.252 /498**.

| Before | After | Why |
| --- | --- | --- |
| In build 497, removing a saved rule hid it as soon as the draft was edited. Adding a common folder could place it below the visible list. | The newest additions and the rules pending removal come before saved rules. Each state is labeled beside its path. | The list shows which rules will change after saving. The previous rule remains inspectable until the save is confirmed. |
| A three-row scroller left unused room inside the wider Settings workspace. | One visible scroller uses the available panel height. Add a folder, Edit patterns, common folders and the save footer keep their positions. | More paths fit without making the controls move out of view. |
| The common-folder buttons looked actionable when the same pattern was already in the draft. | Exact matches are disabled and their accessibility labels identify that they are already in the draft. | Each enabled shortcut can add a rule. |
| Settings used the same empty presentation before and after reading the saved preferences. | The empty state identifies whether saved rules have loaded. | A disconnected or loading workspace gives an accurate account of what it knows. |

The saved and draft arrays retain their order for review and saving. The visible list orders changes first. If a saved pattern appears twice, removing one occurrence leaves the same matching rule and therefore a Saved label. The raw editor and the review retain access to the full draft. The engine checks the saved preferences against the draft’s baseline before applying edits.

## Verification

- The focused suite passed 28 XCTest cases. The 720 × 740 Settings window has one rules scroller with a 250-point viewport in both appearances. Both pending labels fit beside the expected paths. The duplicate-pattern and discard checks preserve the saved definitions. Mounted tests distinguish an empty saved list from rules waiting to load.
- The complete Swift package finished without failures. XCTest reported 916 cases with seven opt-in skips. Swift Testing passed 283 cases.
- In isolated copies of the signed 497 and 498 builds, the same fixture starts with 15 rules. On 497, the active viewport showed three rows and the edited removal disappeared. On 498, scrolling down, adding Music and removing Legacy Archive left both pending rows at the top of the visible list. The raw editor showed the draft. Review showed the full saved and draft patterns.
- Discard restored all 15 settings. The final signed candidate wrote exactly the replacement of `~/Legacy Archive/**` with `~/Music/**` in the fixture config. The sample file’s SHA-256 matched across the runs. The test apps and their helpers closed with no removal operations recorded.
- The packaged helper passed the native integration suite and its hash matches the final candidate. The 497 comparison bundle’s Info.plist, desktop executable and helper retained their recorded hashes.

Live verification used the dark main workspace. The narrow window and light appearance were checked with mounted layout tests. VoiceOver speech and physical scrolling frame times remain open.
