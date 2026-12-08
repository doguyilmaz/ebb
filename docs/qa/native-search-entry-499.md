# Search matches and the first scan action

November 25, 2026. Prepared build **0.8.253 /499**.

| Before | After | Why |
| --- | --- | --- |
| A Tasks result always preceded a Pages result. In build 498, typing `apps` preselected App updates and Return opened the Updates tab. | Each section is ordered by its strongest local match. An exact Apps title leads the list and the keyboard selection. | What appears first matches what Return will open. App updates remains reachable. |
| The apostrophe in “See what’s busy” required the same punctuation in a full title query. | Straight and typographic apostrophes match the same title. | A standard keyboard can find the activity view using its displayed wording. |
| Quick Actions explained that a scan was needed and showed a disabled Check for changes control. | Choose a scan location opens the existing picker after the popover closes. The saved-scan state presents Check for changes for the location shown. | The first-use guidance has a direct next step, and scanning still starts from an explicit location decision. |

Search keeps its four scopes and result sections. Empty queries retain the default order. Scanned-file responses retain their search order and appear after local commands in All. Arrow keys and Return follow the visible result order. A Check for changes action retains its saved source and verifies it again at execution. The first-scan picker checks the same busy state as the toolbar, both in the popover and after native dismissal.

## Verification

- The final focused suite passed 40 XCTest cases. It checks result order and first selection, retains every existing task, checks the four search scopes, and tests deferred presentation and the busy transition. The 440-point Quick Actions panel fits all three groups in light and dark. The native search field, list and 640 × 556 panel retain their bounds across scope changes.
- The complete Swift package finished without failures. XCTest reported 918 cases with seven opt-in skips. Swift Testing passed 283 cases.
- Launching isolated copies of signed builds 498 and 499 reproduced the change. Quick Actions in 499 opened the location sheet with the Scan location button disabled until a selection. Cancel returned to the first-use workspace. In the delivered 499 build, Quick Actions Search focused the input and `apps` selected Apps above App updates. Down selected App updates, Up returned to Apps, and Return opened the Library tab in the fresh workspace. The keyboard shortcut and straight-apostrophe activity query also passed in the initial 499 candidate.
- All demo helpers stopped. Each sample file retained its hash, and the isolated states contained no saved scan or operation record. The final helper is identical to the one that passed the packaged native integration suite. The 498 comparison bundle retained its recorded checksums.

The live checks use one display, the main workspace and a local demo home. Multiple-display placement, VoiceOver speech and frame times remain open.
