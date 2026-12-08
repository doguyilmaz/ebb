# Switching between duplicate matches · 0.8.694 (940)

The comparison pane keeps two native file captions mounted as the user moves between matches. Each column updates its file, location, review state and controls. The copy list updates its AppKit style, row height and insets on first display and when switching between Groups and Compare.

## Native window measurements

Five independent release processes per revision alternated on the same Mac. Each process opened a native window with an 8,192-copy match, explicitly kept an extra copy out of review, and alternated with a two-copy match. Each run checked the selected match, both displayed file paths, outline count, retained choice, rail frame and the last offscreen copy. The elapsed and main-thread intervals cover selection through synchronous layout. The table reports medians across processes. Each warm process summary uses 12 selections in each direction.

| Measurement | 939 | 940 |
| --- | ---: | ---: |
| First selection of the 8,192-copy match | 64.08 ms | 49.26 ms |
| Return to the 8,192-copy match | 43.45 ms | 31.23 ms |
| Main-thread CPU for that return | 43.45 ms | 31.22 ms |
| Return to the two-copy match | 30.59 ms | 17.32 ms |
| Transitions reusing both native captions, per process | 0 of 26 | 26 of 26 |
| Median peak resident memory of the fixture process | 83.5 MiB | 81.2 MiB |

The mounted pane produced byte-identical PNGs between revisions in each appearance. Physical pointer-to-display latency and long-session memory behavior remain open. [Light](../../dist/native/Comparisons/939-940/compare-light.png) · [Dark](../../dist/native/Comparisons/939-940/compare-dark.png) · [Raw timings](../../dist/native/Comparisons/939-940/paired.json) · [Native window fixture](../../dist/native/Comparisons/939-940/probe.swift).
