# Native desktop coverage

Branch: `feat/native-studio`, based on `feat/native-craft`. Base comparison: `feat/native-macos`. The rejected editorial experiment remains on `feat/ebb-disk-atlas`. This branch changes the native client and its packaging, not the web UI.

| Web capability | Native counterpart |
| --- | --- |
| Overview capacity, cleanup estimate and volume composition | Capacity ring, separate cleanup panel, interactive overview treemap, category bars and readable horizontal age chart |
| Quick cleanups and latest changes | Preset review and latest-scan diff rows |
| Explore sunburst, treemap, icicle, list and files | Retained Core Animation disk maps, nested treemap, custom AppKit table cells and in-pane chart expansion |
| Folder drill, parent/root navigation, allocated/unique and age coloring | Compact custom mode strip, breadcrumbs, display menu, proportional folder inspector and bounded folder cache |
| Large/old file filters | Persistent 1 MB/100 MB/1 GB and any/6 month/1 year/2 year filters |
| Picked item, Finder, metadata, related findings, ages and notes | Native path detail sheet, Finder integration, finding details and note editor |
| Cmd-K sections, paths, scans, disks and cleanup presets | Keyboard command palette with cancellable index search |
| Findings safety/category filters, selection and easy bulk selection | Colored size/count safety filters, cleanable-only checkboxes and bulk-selection menu |
| Why/cost/evidence/manual action, shared bytes, note and ignore | Expanded native finding details; ignored findings can be restored |
| App size/library/name sorting and leftover details | Custom native inventory rows, real cached app icons, bundle/Library composition, expandable paths and uninstall review |
| Duplicate search, stop, preferred original and extra-copy review | Native search/progress, per-copy Keep control and reviewed extra paths |
| Sources flow and package/project/cache inventory | Native flow canvas, clickable folders, package disclosures and cache versions |
| History timeline and two-scan comparison | Native Charts timeline, snapshot selectors and growing/shrinking path rows |
| Activity, failures, Trash restoration | Native operation log and backend undo |
| Scan path/workers/thresholds/protection | Native draft form, folder chooser and protection suggestions |
| Background service, reminders and ignored findings | Native service state/actions, draft preferences and Show again controls |
| Web origin access and theme | Native allowed-origin list/removal and system/light/dark appearance |
| Tour, Full Disk Access and terminology | Native guide with permissions instructions, metric explanations and shortcuts |
| Ask Claude about a path/finding | Native metadata-only question/results panel when the engine reports availability |
| Cross-screen cleanup tray | Shared finding/path selection, inspect/remove/clear and review |
| Approval, warnings, blocked/manual items, receipts and undo guidance | Native plan/result sheets using the same approve/execute endpoints |
| Assistant/CLI pending plans | Native pending-plan banner and approve-only review |

Charts expand within the workspace and restore with Escape; underlying scroll positions and shared selections remain intact. The compact native toolbar keeps location and scan time on separate lines of the interface.

The interface keeps custom navigation and table presentation with native typography, input and scrolling. The native guide replaces the web-only guided overlays. Finder and folder picking use AppKit. There is no embedded web view or HTML chart renderer.

## Verification scope

Release tests verify transport and state transitions, including a delayed folder response arriving after a newer navigation. The real-engine sandbox smoke test checks the API-backed screens and plan/approve/Trash/undo lifecycle. Live GUI QA checks visible controls and review gating without cleaning user files.

The assistant depends on the person’s own Claude configuration. Service installation/restart/removal and origin revocation have native controls but were left untouched during GUI QA. No claim is made that the Go scanner itself becomes faster because the UI uses Swift. Layout microbenchmarks do not establish rendering frame rates.
