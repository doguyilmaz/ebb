# Kept app files: native review

Source `875a9c4`, November 16, 2026, following map/duplicate work in `1606129`.

## Behavior

The former single scrolling text list is a fixed 704 × 470-point read-only inspector. A searchable native table lists kept locations; the adjacent pane explains the reason, discovery rule, full selectable path and measured/unmeasured size. Search covers path, reason and association title. Notes are separate and now retain the affected path rather than showing only an unlocated message. If there are only notes, the inspector opens that tab directly.

The files pane remains mounted while visiting Notes. Native keyboard selection, hover, small overlay scrollers and viewport position remain intact when returning. The table disconnects its binding and delegate on dismantling. An unavailable filtered selection falls back only within the visible read-only list; it does not change the app-removal selection.

Live-library and removed-app callers pass inspection freshness. Earlier results are labelled in the header/footer. A removed-app report containing notes but no kept locations now says “Review notes” instead of “0 kept”.

The association explanation reuses `AppFileEvidence`: name/identifier matches, documented locations and declared app groups retain their distinct meanings. This changes presentation, not ownership proof, discovery coverage, eligibility or backend grants. Shared/uncertain/unmeasured files remain excluded from removal. Pearcleaner/Mole parity and broader discovery remain open.

## Verification

- `/tmp/ebb-kept338-verified-tests.log`: ten XCTest functions plus two Swift Testing functions passed after the final change. Includes mounted layout, read-only search/selection, native keyDown navigation, teardown, file evidence and signing metadata presentation.
- The native list test initially invoked an unsupported `moveDown:` selector. That test-harness error was corrected to a real down-arrow key event; `/tmp/ebb-kept338-keyboard-tests.log` and the final run pass. No product defect is claimed from the unsupported selector.
- `/tmp/ebb-kept338-final-tests.log` additionally exercised absent-app state, intake, layout, startup, store and watch ownership. Those related suites passed. Its one failing test was the selector case above; its skipped real-helper integration is tracked separately in the package evidence.
- Mounted renders cover 200 kept locations, very long explanations, ordinary short explanations, previous results, notes-only and empty results in light and dark appearances. Scroll view rectangles remain inside the fixed panel, with small overlay scrollers.
- A real segmented-control action switches Files → Notes → Files three times: the same native table remains, row 20 stays selected and the 1,000-point viewport position and panel frame do not move.
- Retained example renders: [light](native-kept-files-light.png), [dark](native-kept-files-dark.png), [notes](native-kept-notes-dark.png). Long-reason stress renders remain in `/tmp/ebb-kept338-renders`.

The native control tool initially returned `cgWindowNotFound`, but recovered later. Live build 338 displayed the fresh ByHost Helper QA check, its excluded shared preference file and the new searchable two-pane inspector. The long plist name stayed within the detail header and the reason/path occupied a bounded scrolling region. Dismissing the inspector left removal selection unchanged. The owned-helper integration also passed; [final package evidence](native-build-338.md). Whole-app keyboard, VoiceOver and performance acceptance remain open.
