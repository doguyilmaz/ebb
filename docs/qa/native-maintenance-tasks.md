# Balanced Maintenance tasks

November 17, 2026. Sources `2d84bdf` / `b61b40f`; prepared **0.8.139 /385**. Scoped live layout, accessibility grouping and review/navigation acceptance pass. All seven parent workstreams remain open.

## User-facing change

Finder previews and Spotlight search now share one two-column surface with equal task widths and aligned actions. Each task shows its purpose once, a clear scope, its current status and a review/choose action. The previous duplicate purpose paragraphs are replaced with short next-step guidance. The full selected Spotlight path remains in the scope help while the visible name truncates in the middle. Apple's reindexing guide and Background items navigation remain available below the task surface.

Status text uses the full task width, with Stop/Cancel/Details and completion time on a separate line. The fixed status region accommodates three message lines and controls; running/results/errors do not insert a new section or move the primary actions. Existing task admission, folder verification, review sheets, failure details and cancellation operations are unchanged. This is a presentation change, not expanded maintenance authority.

## Tests and visual evidence

**35 unique focused native functions pass:** 32 XCTest and three Swift Testing functions, no skips/failures. The existing matrix covers nine states at 900/1112-point widths in light/dark appearance (36 page renders), plus long-path review and long-error details. Across the page matrix, the document remains 510 points tall in a 609-point viewport, so initial content fits without scrolling. The two task actions share the same vertical position.

A new same-host test drives an injected, held operation through running → stopping → stopped → completed. It verifies the exact same native scroll/document objects, unchanged viewport/document size and stable painted heading/action coordinates. OCR also verifies each new status was actually drawn, preventing a stale-view false pass. No real macOS maintenance command runs in these tests.

- [Idle, narrow/light](native-maintenance-tasks-idle-light.png)
- [Completed, narrow/dark](native-maintenance-tasks-complete-dark.png)
- [Running, narrow/dark](native-maintenance-tasks-running-dark.png)
- [Folder review failure, narrow/light](native-maintenance-tasks-error-light.png)

The renders establish the tested layout bounds, not frame-time performance or all accessibility settings.

## Live acceptance

Initial prepared384 verifies the page fits at the default window, the two actions align, Finder review opens with the demo operation disabled, Escape returns to Maintenance, and native folder chooser cancellation restores the original action. No system refresh or removal ran.

Live384 exposed an accessibility issue absent from the image-only checks: text from the two columns was flattened into a single interleaved reading element. Source `b61b40f` explicitly contains and labels each task as its own accessibility group; the same 35 focused functions pass after this correction. Final385 exposes a Finder previews container with its own description and Review refresh button, followed by a Spotlight search container with its own description and Choose folder button. The columns no longer interleave in the accessibility tree. Finder review/Escape was rechecked, and Background items navigation followed by return to Maintenance preserved the page and grouped controls. The final capture shows both task areas and the helper link inside the content pane. The QA app was closed and its absence confirmed. Prepared384 remains preserved as the intermediate comparison.

This verifies native accessibility structure, not VoiceOver speech or full keyboard traversal. No real system maintenance command was executed; running/stopping/failure behavior was verified with injected operations in the native tests. Physical frame-time and app-wide accessibility acceptance remain open.

## Preservation and cleanup

The exact prepared385 bundle passes strict/deep signature verification. **111 prior comparison apps /555 recorded hashes** and the owned fixture file remain unchanged. Both intermediate384 and final385 prepared/QA apps are preserved. The native scratch retained from383 was reused through the two layout builds and is now removed, together with the finished Go cache and redundant renders: **13,100 files /1,397,268,480 allocated bytes**, after terminal-session, process/open-file and exact directory-identity checks. Four evidence renders remain in the repository. [Verification record](native-maintenance-tasks.json).
