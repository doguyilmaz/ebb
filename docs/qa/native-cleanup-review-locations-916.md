# Telling cleanup targets apart

Build 0.8.670 (916) gives two paths such as the composed and decomposed spellings of `/Archive/café.pdf` distinct location numbers wherever they would otherwise look identical in the cleanup list. The number stays with the same UTF-8 spelling when rows reorder. Details show the full path and its exact spelling. Ordinary same-name files keep their folder captions. Non-ASCII paths without a collision have an optional spelling disclosure.

## What the native checks cover

The fixture from build 915 rendered two identical-looking rows and accepted a differently spelled path as the recorded keeper. The paired 916 fixture checks both row labels, both detail views, and the selected keeper versus an unchecked copy with the same visible spelling. The review and detail were mounted at 820 × 540 and 560 × 360 points in light and dark appearances. The kept list was also checked at 620 × 360 points. When explicit retained paths contradict a recorded keeper, the kept list and the item detail omit the unsupported keeper attribution. [Compare the screens](../../dist/native/Comparisons/915-916/review.html).

The final targeted run passed 60 XCTest cases. One additional native store integration test ran against the signed package’s helper in an isolated temporary home. It searched a chosen folder, previewed PNG and PDF copies, checked the recorded keeper, moved the reviewed copies to the fixture Trash, and restored them. The fixture was removed after the helper exited. [Packaged helper result](../../dist/native/Comparisons/915-916/folder-smoke.json).

The same-directory pair is represented by native records. Real filesystem coverage from build 915 comprised two temporary APFS folders, individually restored files and independently checked bytes and identities. A provider that permits both spellings in one directory remains to be tested. [File-operation evidence](native-browse-cleanup-paths-915.md).

## What happens while Storage is idle

On a Mac14,9 running macOS 26.7.1, a fresh build 915 process stayed on Storage for an 18-second observation before four round trips through a 2,000-entry Browse directory. At 15.73 seconds the desktop consumed 70.35 ms CPU in one interval and reached 61.24 MiB physical footprint. Another interval after navigation consumed 64.61 ms at 45.57 seconds. The benchmark verified the fixture fingerprint and helper exit.

A separate build 916 launch with no navigation reached 59.75 MiB and used 69.12 ms CPU in the interval ending at 15.61 seconds. It then held near 59.7 MiB through 23.6 seconds. A second launch sampled the desktop process for three seconds across the same event. The stacks include AppKit capturing the window and writing its compressed snapshot, including 49 samples in zlib under the AppKit writer. Those launches used the intermediate signed 916 package before a final display-only keeper check. [Time series](../../dist/native/Comparisons/915-916/idle-samples.json) · [Selected stack frames](../../dist/native/Comparisons/915-916/snapshot-stacks.txt).

The snapshot can occur before the user opens Browse. The sample identifies work during the burst. It cannot attribute every allocation or settle long-run memory retention. First-entry Browse rendering remains a separate measurement.

## First entry to the Browse list

Three fresh launches of the final 916 build opened Storage and clicked into a folder with 2,000 entries. The first observed content change was at 131.6, 140.6 and 136.9 ms. The last was at 193.5, 195.1 and 193.8 ms. Each run reached the expected item count, scrolled the table and returned to Storage with fixed window bounds. Source fingerprints matched afterward.

A separate one-second process sample spanning the click captured native table cell creation, search-field creation, and AppKit and Core Animation display work. Attaching the sampler substantially perturbed the result (439.8 ms to the last change). The counts include nested frames across the whole interval and do not isolate the input delay or establish a dominant cause. Use the three unsampled controls for latency comparisons. [Frame observations](../../dist/native/Comparisons/915-916/browse-entry.json) · [Selected entry stacks](../../dist/native/Comparisons/915-916/browse-entry-stacks.txt).
