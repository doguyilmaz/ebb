# Native Settings text inputs

Prepared **0.8.175 /421** from `40f85ff`.

The first full run for build 415 recorded a 25-to-34-point height change in the Low-space reminder field at the compact width in dark appearance. Isolated repeats held their geometry. A new baseline mounted the complete Settings pane at 720 and 1,112 points in light and dark appearance. Its underlying AppKit field returned no accessibility label in all four cases. A separate dark render of the first AppKit replacement showed white corner pixels from the standard rounded bezel.

The Low-space reminder now uses the same native editor as the Scanning fields. General reserves a fixed 92-by-34-point slot. Scanning keeps its 28-point slots and 25-point outlines, including the flexible-width location field. Settings and workspace search draw their surfaces using the same tint and edge colors. A focused control has a thin blue outline. The system’s Increase Contrast setting uses a stronger unfocused edge. The editor retains AppKit selection, typing and field focus.

The mounted General check measures the initial slot and the native field through focus, real typing, validation, discard and the saving interlock. It checks the AppKit label and contextual help, verifies that bad input stays in the draft, and accepts zero, the upper limit and Arabic-Indic digits. The Scanning checks measure the same field and chooser while typing or selecting a folder. An offscreen appearance check samples both corner regions of each dark field style and checks the focus and blur colors in the same frame. General and Scanning renders at both widths were checked for field alignment. These checks measure native geometry and colors. Foreground VoiceOver traversal remains open.

## Packaged validation

The 25 focused checks passed. The complete Swift run passed 1,060 tests with seven opt-in skips. Four Go race checks passed across settings validation, settings during scans and protected routes. The exact packaged helper round-tripped 35, 100000 and 0 in an owned sandbox, refused negative, over-limit and nonnumeric values, and rejected a wrong token. The protected fixture and its settings were intact. No global scan ran.

Strict signature and version verification passed. All 735 hashes across 147 earlier comparison bundles matched. The build and test scratch was idle when removed, releasing 1,386,172,416 allocated bytes.
