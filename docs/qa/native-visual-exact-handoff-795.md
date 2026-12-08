# Search for exact copies from a visual comparison

Build **0.8.549 /795** adds **Check exact copies** to Similar images and Similar PDFs. The native sheet displays the search folder, the reference and the currently compared file. The comparison file is selected initially when available. Cancel returns to the same comparison. Starting a new search explicitly replaces the earlier Exact copies result and its draft. The sheet signals that before the user starts.

The app verifies the chosen file against the current visual catalog. It sends the same file stamp to the independent folder search, which checks it again before accepting its reference. Only byte-identical results from that search can enter the existing review flow. A stale file, changed scope or different connection cannot start the new search. The visual result stays available when returning to its mode. Older helpers keep their normal separate search entry points.

## Verification

- A signed 795 photo comparison handed the selected 49 KB export to Exact copies with the same folder and two exact copies. The export was kept and just the reference was proposed for Trash. The review was discarded. The foreground keyboard replay on the final package used Tab to focus the selected row and Return to start. The selected candidate and first keyboard target are shown independently when the sheet opens. The outer focus treatment uses the same thin ebb outline as the shared control style.
- The earlier 795 UI trial confirmed that opening and cancelling the sheet left the previous exact result and excluded-match draft intact. Two same-size PDFs with no measured visual difference returned zero byte-identical matches for the edited document. An edit to the selected PDF while the sheet was open stopped the handoff and the prior exact result stayed in place. The trial and final package have the same helper hash. The final UI trial exercised the revised focus treatment for photos.
- The synthetic photos and PDFs matched their starting fingerprints after restoring the controlled test edit. The exact search did not create a global scan. No foreground review was approved. The app and its helper exited normally.
- 56 focused XCTest cases passed and three opt-in tests passed separately with the packaged helper. The mounted sheet checks long filenames, both appearances, the replacement warning, scope and action bounds. All 30 Go packages, `go vet`, and the dupes, app and server race suites passed. The HTTP regression verifies success with the original stamp and refusal of a same-size edit before inventory or result publication.

Keyboard verification covers Tab and Return. Spoken VoiceOver, physical frame pacing and live cloud providers remain separate release checks.

[Foreground captures](../../dist/native/Comparisons/794-795/visual-exact.html) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/794-795>)
