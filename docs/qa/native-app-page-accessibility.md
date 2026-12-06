# Retained Apps page accessibility

November 17, 2026. Source `26ddc93`, prepared **0.8.127 /373**.

Live372 exposed disabled Library controls and its native tables in the accessibility tree while Left behind was visibly active. Opacity, hit-testing, disabled state and the existing SwiftUI accessibility-hidden modifier alone did not exclude the retained subtree.

The retained Library pane now establishes a containing accessibility element before applying its hidden state. View identity, opacity, table ownership, selection and geometry remain unchanged. No timers, new hosting surfaces, navigation animation or content recreation were introduced.

## Verification

- **21 focused native functions pass**: 17 XCTest and four Swift Testing. The new same-host test traverses Library → Left behind → Updates → Library and verifies the identical native table and unchanged enclosing viewport frame. Existing list/grid lifecycle, readiness, retention and Removed Apps layout tests pass.
- A diagnostic attempt to inspect SwiftUI accessibility through an offscreen component host returned no accessibility children even on the visible baseline. It cannot prove the live defect or its resolution and was not retained as a misleading passing test. Accessibility acceptance below comes from the running packaged app.
- Live373: the installed Library exposes its search, native table, app detail, file outline and review controls. Left behind then exposes only its own welcome/status controls, with no disabled Library search/table/outline/actions. Updates exposes only its managed-app workspace, again with no hidden Library controls. Returning to Library restores its native controls and selected Companion fixture. The settled screenshot paints its list and detail correctly. This is scoped accessibility/interaction acceptance, not a physical-frame timing or full VoiceOver certification.
- Prepared373 and the independent QA bundle pass strict deep signature verification. The normal installed application is unchanged. All seven parent workstreams remain open.

## Preservation and cleanup

After terminal build completion, unused owned Swift build, Go cache and render directories were removed only after no-open-file and UID/device/inode/non-symlink checks. **1,455,857,664 allocated bytes /13,059 files** were removed. All **99 earlier comparison applications /495 tracked bundle files** and **13 owned fixture files** retain their hashes. Prepared373 passes strict deep verification afterward; both372 and373 remain available. No worktrees were created; unrelated `.agents/` and `semantic-review/` remain untouched.
