# Linked pages in Exact copies

Build **0.8.481 /727** keeps the previous verified PDF pair on screen until both copies of the requested page are ready. The page controls pause during the turn. A temporary read failure leaves both earlier pages open and offers a retry of the pair. When a reader finds a changed copy, the workspace clears that copy, unlinks the pages and keeps the other verified page open.

Opening previews remains explicit. An unopened card can load at the page of its linked copy. Linking two cards already showing the same page leaves an in-progress detail read alone.

## Compare 726 and 727

In Duplicates, find two identical multipage PDFs under a disposable folder. Open Compare, load both previews, link pages and turn a page from either card. The regression holds the second page read after the first finishes. The previous source shows page 2 beside page 1. Build 727 keeps page 1 beside page 1 until page 2 is ready in both copies.

The local gallery records the idle, reading and unavailable states in 727 at 214 × 100 pt per card, in both appearances. The reference packages and the gallery are listed in the [comparison catalog](native-comparison-catalog.md).

## Verification

The controlled reads verify that a held or temporarily unavailable page cannot change either visible page or add its staged image to the cache. A pair retry publishes both pages. A changed copy loses its cached pages and has no stale retry. The already aligned detail-read control verifies that an in-flight inspection can finish. Mounted AppKit captures verify equal document bounds in each state and show that the failure message and Retry fit inside the initiating card.

The focused selection passed 61 native tests. The 727 app passed deep, strict local signature verification. The folder comparison test used each build's bundled helper to find separate, byte-identical two-page PDFs and verify their file stamps. The exact-linked coordinator opened both copies of page 2 with the native renderer and matched its pixel data against an independent read. The same fixture verified the exact Trash proposal, the retained copies and byte-for-byte Undo without creating a global scan.

## Resource comparison

The same 16,800-file saved scan ran on a Mac14,9 with 32 GiB RAM, macOS 26.7.1, APFS and AC power. Two measured pairs alternated the starting build after a warmup per build. Each launch started fresh app and helper processes with warm OS caches. Idle counters were sampled over 10 seconds after the in-process startup milestones.

| Observation | Build 726 | Build 727 |
| --- | ---: | ---: |
| Workspace mounted, observed range | 305–493 ms | 400–518 ms |
| Folder map mounted, observed range | 400–596 ms | 495–629 ms |
| Desktop idle CPU time, median | 96.88 ms | 99.56 ms |
| Desktop idle physical footprint, median | 40.82 MiB | 40.98 MiB |
| Desktop idle RSS, median | 117.17 MiB | 117.40 MiB |
| Desktop lifetime peak footprint, median | 58.90 MiB | 59.13 MiB |
| Helper idle CPU time, median | 1.58 ms | 1.06 ms |
| Helper idle physical footprint, median | 11.27 MiB | 11.34 MiB |
| Desktop idle disk writes in every run | 384 KiB | 384 KiB |

The workspace difference for 727 ranged from 92 ms earlier to 213 ms later within a pair. The helper recorded zero idle disk reads and writes, and the harness verified the generated files and saved scan after the runs. Every helper exited when its app quit. [Raw observations](native-exact-pdf-linked-pages-727-resources.json).

The foreground session was locked. Geometry comes from mounted components. The resource run measures opening a saved Storage view and a short idle interval. Physical display frame pacing and repeated PDF inspection resource use remain open.
