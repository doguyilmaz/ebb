# Compare prepared macOS builds

Open `dist/Compare Apps/Compare.html` to find a pair by screen name, build number or marketing version. The page works offline and links to the side-by-side gallery and QA notes when available. The pair button copies the path of the Finder folder containing both apps. The `.app` shortcuts in Finder include the design family, marketing version and build number. `README.md` lists the same collection.

Start with **Tasarım karşılaştırmaları** for the five design families against Native 740 and the recorded first-launch comparisons. The fixed Native build makes these comparisons repeatable after newer builds arrive. Both build labels appear on each row and can be searched by family, version or build number.

| Folder | Use it for |
| --- | --- |
| `01 Tasarım aileleri` | Compare the Classic, macapp, Preview, Refined and Studio bundles. The Native builds have their own sections below. |
| `02 Referans sürümler` | Revisit a specific design or behavior checkpoint. |
| `03 Güncel Native` | Open one of the latest five signed Native builds. |
| `04 Arşivdeki Native` | Find an earlier checkpoint that has rolled out of the latest five. |
| `05 Önce ve sonra` | Open a folder such as `445-447` to find its `Önce` and `Sonra` shortcuts side by side. |

Quit ebb between builds and confirm the build number in **About ebb**. Use the same fixture, window size, appearance and location within the app for each run. Reuse the saved images for the first-launch comparison when the usual app already has scan data. For elapsed time or resource comparisons, record which bundled helper is running and whether it was freshly started.

`dist/Compare Apps/index.json` records each shortcut, its actual bundle path, version and purpose. Its `comparisons` entries give both build numbers, the route through the app and the QA record. Set `designReference` to `true` for fixed design pairs and reference galleries. Recorded screenshots live next to their build pair under `dist/native/Comparisons`. A new pair should link directly to the gallery where available, and the QA record should give the fixture and the steps to repeat.

Keep labelled examples of the distinct design families. When a new Native build enters the latest five, move the oldest eligible package to `~/Developer/Archives/ebb/retired-native` and update the shortcut and pair links. Check the version and signature of each bundle involved in the move, then resolve every catalog shortcut and pair link.

Archived Native builds can use transparent macOS filesystem compression. Finder launches them at their original paths. The launch benchmark expands both isolated copies before timing so that an archive’s storage settings cannot skew the comparison.

After updating `index.json`, run `python3 scripts/native-comparison-catalog.py` to refresh the page and its Finder pair shortcuts. Run it with `--check` to verify that both are current and that the indexed shortcuts resolve to executable bundles with matching versions. The pair folders link to the same bundles using relative paths. The compressed archive is linked from the page with its separate index and single-build restore instructions.
