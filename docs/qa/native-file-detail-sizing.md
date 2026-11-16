# Stable file-detail sheets

Prepared **0.8.110 /356**, source `14d5110` on `feat/native-redesign`. This addresses the sparse file-detail sheet observed in live354, within workstreams 1 and 2. [Source/package and verification record](native-file-detail-sizing.json). It does not close the broader UI redesign or any of the seven parent workstreams.

## Change

Known files and links open a **660×440** sheet. Folders and unknown targets retain **740×560** for their analysis. The choice is captured before presentation from the selected list/search item or already-rendered map node. It requires no additional filesystem lookup or service request and is not inferred from a filename extension. Out-of-tree paths, summary nodes, malformed paths and unknown kinds retain the standard layout.

The presentation target is separate from the asynchronously loaded explanation. Loading, failure, reconnection and retry do not choose a new sheet size. Even a response whose kind differs from the captured hint stays within the existing sheet and can scroll; the window is not resized after arrival. Choosing a new target or resetting Browse still resets/closes the presentation normally.

File size, modification date and reclaimable-space metadata share one readable row. Folder metadata remains stacked next to its age chart. A first shorter-panel render exposed the existing note's Save button being clipped; arranging file metadata across the available width makes the short note and its action fit. Location disclosure, notes, findings, Ask, Finder, folder navigation and reviewed cleanup remain available. The cleanup button's label has a fixed width so its painted bounds remain stationary when inclusion changes.

Final inspected samples: [file, light](native-file-details-compact-light.png), [file, dark](native-file-details-compact-dark.png), [long filename and note, light](native-file-details-note-light.png), [long filename and note, dark](native-file-details-note-dark.png). These are non-key AppKit component hosts, not live screenshots of a newly opened sheet.

## Verification and limits

- **44 XCTest +16 Swift Testing functions pass.** Coverage includes captured target classification from lists/maps, Unicode names, base-path lookalikes, unknown and summary nodes, state reset, stale/cancelled explanation and age responses, search/catalog/native controls, command connection ownership and map callback lifetimes.
- **28 component states** cover seven content/error fixtures ×two appearances ×two captured layouts. Basic file metadata and an existing short note have measured native document bounds no larger than their scroll viewport, including horizontal overflow checks. Folder content shown under a stale file hint remains in the captured viewport instead of enlarging the sheet.
- Same-host loaded → loading → error → disconnected → loaded transitions preserve fitting size and **identical pixels in the Done control region**. The cleanup toggle preserves its painted leading/top bounds. OCR initially reported one- to two-point shifts; comparing actual painted controls avoids treating approximate word recognition as window movement.
- Final file and long-note light/dark samples and folder analysis were visually inspected. This verifies the stated component geometry and readability, not physical frame timing, real sheet presentation, keyboard focus or every disclosure/save journey.
- Live CUA remains unavailable: getting the existing owned QA application returned `cgWindowNotFound`. QA354 was left unchanged. Live355 browser-registration acceptance and live356 sheet acceptance remain open together.
- Packaging and strict deep signature verification pass. The exact356 packaged helper passes the owned app-inspection/browser-registration review, stale refusal, Trash and byte-for-byte Undo smoke. All 82 earlier comparison bundles /410 files remain unchanged; the normal target and QA354 were not replaced.
- No Go or web source changed in this delivery; their broad suites were not repeated. The pending web typecheck dependency issue from355 remains separate.

The extreme UInt64 fixture also exposes a pre-existing formatting limitation: `DiskFormat.bytes` clamps to `Int64`, so values above that range display the capped value. This is source-traced and remains in the correctness backlog; the extreme-size render is evidence of layout capacity, not a claim that that displayed value is numerically correct or observed on a real disk.

Owned build, Go-cache and temporary render directories were removed after an open-file check: **1,360,732,160 allocated bytes /12,785 files**. All 82 earlier packages, the new356 package, source fingerprints and retained QA renders were reverified afterwards.
