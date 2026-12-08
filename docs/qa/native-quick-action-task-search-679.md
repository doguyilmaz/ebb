# Quick Actions opens a task search

Build **0.8.433 / 679** gives Quick Actions a **Find a task…** entry. It opens Search ebb in Tasks with a blank field and the chosen group’s three actions at the top. The entire task catalogue remains searchable, including direct routes for image comparison, PDF comparison, app leftovers and Homebrew updates. Typing uses the normal intent ranking. The scope picker also offers files, pages and disks.

This entry has an independent search state for the current panel. Command-K and the toolbar’s general Search retain their previous query, scope and selected result. Quick Actions hands over only after its popover dismisses and the original window can receive the search panel. A task search skips disk-catalogue loading until its scope includes disks.

## Verification

- In signed build 678, parked a Files search for `Harbor Report`, closed Search, switched to **Manage apps** in Quick Actions and clicked **Search…**. The old entry reopened Files with `Harbor Report` still in the field.
- In signed build 679, scanned an isolated library containing two `Harbor Report.txt` files in separate year folders. Selected the 2025 copy in Files, closed Search with Escape and clicked **Find a task…** from **Manage apps**. The panel opened in Tasks with an empty field and put app removal, leftovers and background helpers first. Searching `compare PDF pages` and pressing Return opened Duplicates in Similar PDFs mode.
- Pressed Command-K and verified the original Files query, both results and the selected 2025 copy. Return opened the exact 2025 path in Browse. Both runs preserved the hashes of all eight saved fixture files and released their helper records when the app quit. The previous 678 comparison bundle retained its original executable, helper and metadata hashes.
- The `Palette|QuickAction` Swift selection passed 52 tests with one opt-in test skipped. The bundled helper also passed five bound-scan checks, including saved identity, replacement refusal and explicit recovery. The prepared 679 app passed strict deep code-signature verification.

The foreground run exercised the pointer and keyboard handoff on the current macOS host. VoiceOver, other macOS versions and whole-app frame pacing and resource use were outside this verification.
