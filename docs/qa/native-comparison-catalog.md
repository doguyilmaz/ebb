# Compare prepared macOS builds

Open `dist/Compare Apps/Compare.html` to find a pair by screen name, build number or marketing version. The page works offline and links to the side-by-side gallery and QA notes when available. Use the build buttons to copy the exact Finder shortcut path. The `.app` shortcuts in Finder include the design family, marketing version and build number. `README.md` lists the same collection.

| Folder | Use it for |
| --- | --- |
| `01 Tasarım aileleri` | Compare the Classic, macapp, Preview, Refined and Studio bundles. The Native builds have their own sections below. |
| `02 Referans sürümler` | Revisit a specific design or behavior checkpoint. |
| `03 Güncel Native` | Open one of the latest five signed Native builds. |
| `04 Arşivdeki Native` | Find an earlier checkpoint that has rolled out of the latest five. |

Quit ebb between builds and confirm the build number in **About ebb**. Use the same fixture, window size, appearance and location within the app for each run. Reuse the saved images for the first-launch comparison when the usual app already has scan data. For elapsed time or resource comparisons, record which bundled helper is running and whether it was freshly started.

`dist/Compare Apps/index.json` records each shortcut, its actual bundle path, version and purpose. Its `comparisons` entries give both build numbers, the route through the app and the QA record. Recorded screenshots live next to their build pair under `dist/native/Comparisons`. A new pair should link directly to the gallery where available, and the QA record should give the fixture and the steps to repeat.

Keep labelled examples of the distinct design families. When a new Native build enters the latest five, move the oldest eligible package to `~/Developer/Archives/ebb/retired-native` and update the shortcut and pair links. Check the version and signature of each bundle involved in the move, then resolve every catalog shortcut and pair link.

After updating `index.json`, regenerate the page with `python3 scripts/native-comparison-catalog.py`. Run it with `--check` to verify the page is current and that the indexed shortcuts resolve to executable bundles with matching versions. The compressed archive is linked from the page with its separate index and single-build restore instructions.
