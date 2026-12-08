# Native storage flows — 0.8.28 /274

This wave addresses both missing mapped storage and native graph presentation. No cleanup feature or API field is removed. Native and web continue to use the same authenticated source response.

## Reproduced issues

Three Go functions fail against the original implementation with fifteen assertions: files directly inside the scan root are absent; a root with no subfolders maps zero bytes; folders below the twelve largest (and their owners) disappear entirely. The native color baseline has two functions: one fails with eight assertions when identical groups change size order. The other same-owner case already passes and is retained as a regression guard. These are source-data/color defects, not security vulnerabilities.

The normal detector path already excludes overlapping non-growth targets. An initial overlap concern is not reported as a proven duplicate-counting defect. Growth records without actions are excluded by Sources. The new attribution guard still keeps a stale/oversized target inside its recorded place budget and avoids assigning a parent overlapping a named place to the remainder.

## Data and presentation

The largest twelve places remain separate. Remaining root files, smaller folders and storage shared across named locations go into a browseable summary rooted at the scanned folder. Known disjoint targets retain their owners/kinds in that summary. Its total preserves the existing tree Reclaimable basis, including external hardlink/clone exclusions; it is not changed to logical bytes or raw volume usage. Column/node/link conservation and a shared-clone case are verified. Owner folding remains bounded.

| Before | After | Why |
| --- | --- | --- |
| Root files and smaller locations disappear | Browseable remainder preserves mapped bytes and known attribution | A chart must not silently lose scanned storage |
| Colors follow size ranking | Stable identity colors; both link stages use their owner color | Keep a group recognizable after refresh |
| Tall opaque node cards obscure links | Compact labels, proportional bars and native ribbon drawing | Show structure and labels together |
| Hover rebuilds a SwiftUI geometry body | Cached AppKit geometry and gradients; hover only redraws | Avoid repeating layout work for pointer movement |
| Places navigate immediately; other groups have no selection | Group selection and a separate connection inspector | Make every role inspectable without accidental navigation |
| Owner/kind breakdown is a long eager stack | Native connection list retains all supplied link stages | Provide a complete readable alternative to the chart |
| Expanded chart has separate selection behavior | Pane expansion retains the chosen group with bounded connection details | Use more canvas while keeping context |

## Verification and preservation

The full final release suite passes **244 XCTest +172 Swift Testing functions (416 total)**. Two new XCTest functions and thirteen Swift Testing functions cover color continuity, actual multi-input/output owner colors, complete/direct connections, cached geometry, hit regions, native keyboard navigation, scroll/frame retention, disabled/retired accessibility/menu actions and retained-view callback-owner release. A width change rebuilds geometry once; hover, selection and appearance do not. Gradients use a bounded palette/state cache cleared on appearance changes. These checks establish specific work avoided and lifecycle invariants, not frame rate or universal leak freedom.

Six new Go root functions cover the reproduced gaps, clone storage counted once, conservative parent-target handling and data kept outside the scan. The final full Go suite passes **29 tested packages**. The web suite passes **78 tests /241 expectations**, and the embedded production bundle is rebuilt with **0.8.28**. No response field or TypeScript source change is made; the previous unchanged TypeScript typecheck remains recorded, not described as newly rerun.

Twenty-eight nonvisible component images cover normal/place/owner/kind/long/dense data at **1112×612** and **900×612**, both appearances, plus whole-screen and expanded **1112×704** cases. Normal chart frames stay **(12,85,761,515)** and **(12,85,549,515)** through selection and data variants; expanded canvas width exceeds 1000 points and retains the selected group. The original two-group dataset is unchanged from the [build 273 reference](native-sources-flows-light.png), so its [current full-screen component](native-source-flows-original-light.png) is directly inspectable with the same data. Other retained cases: [all links](native-source-flows-all-light.png), [place](native-source-flows-place-light.png), [owner](native-source-flows-owner-dark.png), [kind](native-source-flows-kind-light.png), [long names](native-source-flows-long-dark.png), [dense scrollable graph](native-source-flows-dense-dark.png), [expanded light](native-source-flows-expanded-light.png), [expanded dark](native-source-flows-expanded-dark.png).

The UI calls its quantity **Mapped storage**, explains the external shared-data exclusion and does not invite summing both link stages as separate storage. The all-connections inspector shows a link count; selected groups show their bytes. Zero mapped storage does not imply a file-free folder. A selected place opens through an explicit Explorer action, Command-Return, double-click or the native connection menu; ordinary selection only changes the inspector. Clear returns to every supplied link. Normal and expanded views share group selection. Selection and resize retain chart scroll in the component checks. Anchoring for changed graph data is implemented but has no independent changed-data refresh fixture yet; view recreation does not persist chart scroll.

The exact packaged helper passes the native integration suite, including a new owned fixture containing a root file and fifteen additional locations. Its graph equals that fixture scan's independent-file total, conserves all three columns and every node's links, and exposes the summary's root path. This equality relies on the explicitly independent fixture files; it is not asserted for external hardlinks/clones, which retain the existing exclusion. The separate smoke client is compiled after adding this probe; no embedded desktop/helper source or binary changes after packaging. Foreground-process handoff and Demo service-review probes also pass. Candidate and closed isolated-QA copy pass strict deep ad hoc signatures. The private 7 MiB installer remains byte-identical; no installed app/service or comparison app is changed. [Machine-readable evidence](native-source-flows.json) records exact hashes, fixtures, logs and limits.

After all jobs exit, **544.21 MiB allocated** of owned SwiftPM and temporary render directories is removed. Free space changes from 40.77 to 41.30 GiB during the observation. Runnable candidate/QA, selected evidence, private files and required embedded web assets remain; no global/user cache is cleaned.

## Limits

Live computer use still returns **Sky Computer Use native pipe startup failed** and **The browser access host is unavailable**. These are nonvisible component renders, not live pointer, keyboard traversal, popover-placement or trackpad observations. Full app FPS/startup, lifetime memory leak freedom, exhaustive security/reference parity and App Store readiness are not established. The engine remains the measured shared native Go/C helper; this change does not claim a full Swift engine migration.
