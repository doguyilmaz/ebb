# Find a target in a cleanup review

The shared macOS review gains a file and location search from 13 planned items onward. The search distinguishes same-named files by their recorded paths and keeps the original action groups and approval scope.

| Before | After | Why |
| --- | --- | --- |
| Build 576 offered action-group jumps and manual scrolling. | Search can bring a recorded path or display title into view. | A folder name can identify one of several files with the same name. |
| The visible rows were the only way to locate a target. | The search bar states how many matches are shown and how many items remain in the review. The confirmation still names the full action count. | Inspecting a subset leaves the original approval scope legible. |
| The first search build, 577, exposed a disabled search field to accessibility while file details were open. | The field leaves the view during details. Escape restores the same query and returns focus to the initiating row. | The file location is the current task while details are open. |

The mounted 820-point mixed review tests light and dark. A folder query brings the permanent action into view, a missing query shows the empty state, and clearing the search restores the initial list. The column heading and confirmation controls retain their positions. Unit checks cover whitespace, case and accents, exact folder paths, explicit and contextual titles, and independent outcomes for files sharing a name.

The first foreground checks used a saved demo scan of 13 owned test files. The same path review opened in 576 and 577, and 578 verified that details hid the native search field. Escape restored the prior query and focused the same row. Pressing Return in an active search with acknowledgement checked did not run the review. Discard left all file and saved scan hashes intact, with zero operations recorded.

In a model-only Debug measurement, the median match durations were 2.1 ms at 1,000 paths, 21.4 ms at 10,000 and 62.7 ms at 30,000. Each query matched the last path. Build 579 moves matching off the main thread at 2,048 items and cancels superseded searches. This measurement omits list rendering and event delivery. Spoken VoiceOver and display frame timing remain open.

The signed 579 package opened a 2,060-file demo review. Replacing the query showed only the new exact target, with all 2,060 items still in the review. Details showed the full path and hid the search field. Escape restored the same query and row focus. Clearing the field restored the list and Discard returned to the saved scan. All 2,060 payload files and both saved scan files retained their SHA-256 hashes, with zero operations and zero active reviews. The exact packaged helper passed the bound-scan smoke test, and build 576 retained its original hashes.

The final package passed 991 XCTest cases and 309 Swift Testing cases. Seven opt-in XCTest cases were skipped. Strict deep signature verification passed for the delivered bundle.
