# Settings workspace redesign

Work in progress after checkpoint `0.8.56 /302`; no feature is removed.

| Before | After / verification target | Why |
| --- | --- | --- |
| A long form mixes immediate app preferences with saved engine rules | Four directly accessible categories: General, Scanning, Protection, Connections | Make destinations understandable without a second sidebar or nested disclosure hunt |
| Appearance is a small selector separated from a distant switch | Three compact appearance previews and menu-bar behavior in one section | Keep visual choices together and distinguish them from scanner configuration |
| Fixed 215-point labels leave long vacant rows | Readable adaptive sections with their controls next to the relevant explanation | Use width for related information without making text tiny |
| Settings above the fold hides protection and scan behavior | All categories visible in the fixed navigation bar | Preserve advanced controls while improving their discovery |
| Failed save is only reported through global store error | Persistent local save result with bounded details; draft survives | Settings also runs in its own native window |
| No way to abandon a multi-field draft | Discard changes restores the last accepted engine settings | Undo only unsaved edits, with no filesystem or settings write |
| A hidden section could retire its service monitor | Once visited, Connections stays mounted and inactive behind other categories | Changing settings categories must not cancel an admitted service operation |
| Search Cancel can clear text without an active editor notification | Wire native control target/action as well as text-change delegate; deduplicate publication | Live QA reproduced the stale filter when the search field was not focused |
| Similar scanning panels had different heights | Paired panels share the intrinsic height of their row; headings and internal sections align | The user's size-consistency feedback is an acceptance requirement, not optional polish |
| General sections had different divider positions and a disconnected service link | Shared section geometry and an explicit service-navigation affordance | Make related controls read as one composed screen |
| Different category width limits left an unexplained right-hand gap | A single content-width limit with matching page insets | Keep the page, controls and footer on a coherent alignment system |

## Retained capability map

General retains System/Light/Dark appearance, menu-bar access and the low-space threshold (including 0/off). Scanning retains default root, folder chooser, worker count 0/automatic through 64, stale-day threshold, large-file threshold and background scan changes. Protection retains editable newline-separated patterns, a folder chooser and all five common-folder suggestions. Connections retains the existing service review/recovery/log workflow, ignored findings, web origins and mounted disks. Full Disk Access and engine/sample-workspace information remain reachable in the header. Scanner settings still require an explicit Save; appearance/menu-bar choices remain immediate. Nothing changes removal authority or a real user's files.

## Evidence to collect

Native cancel action without a field editor, stale/disabled search callbacks and binding teardown; complete draft discard/protection behavior; every category at both 1112×704 and 720×740 in light/dark; native category switching with draft and service-monitor retention; visible save states; live foreground/unfocused search clearing; exact-source package/signature and preservation checks. Do not call this screen complete from a render count alone.

## Visual acceptance and remaining direction

The initial unequal panels were a real presentation defect. An initial measurement also incorrectly compared OCR glyph bounds (different ascenders/descenders) and assumed a color profile; it was replaced with direct rendered surface-edge measurement. The resulting check verifies both panel tops and bottoms in both window sizes and themes, rather than relaxing the requirement.

These Settings changes establish a usable intermediate screen, not an approved final brand direction. The latest user feedback calls for a stronger redesign across the whole product. The next composition pass should reduce the repeated card-dashboard feel: a recognizable disk visualization as the main workspace anchor, a quieter connected information region, and a deliberate action hierarchy. The primary navigation and every feature remain. Do not inflate wrappers or introduce decorative widgets simply to fill a window; do not substitute rounded rectangles, accent colors or more animation for task clarity and visual quality. Verify full-window compositions, not isolated controls alone.
