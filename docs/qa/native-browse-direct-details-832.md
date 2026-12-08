# Open and review an exact Browse file

In signed build **0.8.586 / 832**, Browse List and Large files have native row actions for opening a folder or showing file details. The Finder shortcut and cleanup checkbox still have their own actions. The row action follows Return behavior. Held rows cannot open while their scope updates. A saved list still opens its recorded details, whereas the Finder shortcut and new cleanup selections require live file access.

The file inspector puts the recorded location, disk usage and modification time ahead of the cleanup action in one panel. It keeps the panel above the scrollable area for notes, findings and folder ages. A folder shows its name in the header and its full selected path under Location, including when the helper reports a physical path as its name.

## Isolated signed-app walkthrough

The same local fixture holds two files with the same long name in Camera Originals and Delivery Exports. Their sizes and bytes differ. The 829 baseline exposes Finder in the relevant rows. Build 830 adds the visible row actions and retains the previous detail layout. Build 831 combines the location and cleanup panel. Build 832 corrects the physical-path title seen in the folder detail capture.

In both the **1200 × 792 light** and **1380 × 900 dark** windows, use the candidate's first scan to load the fixture. From Browse, open the root folder details and check its displayed name, recorded location and file-age chart. Return to List, click the Camera Originals folder action and then click the file's Details action. The location identifies the intended file. Add it to the cleanup draft and open its review. The helper reports one proposed Trash move for the Camera Originals path, with approval still required.

Discard the review and return to the same Browse folder. In Large files, lower the minimum size to 1 MB and open both same-named results individually. The same label opens each row's own path. All captured stages retain the window bounds. The fixture files keep their inode, size and byte fingerprints. Discard records no operation and leaves no open review. The isolated helper stops when the app quits.

## Coverage

The full 831 suite ran 1,250 XCTest cases with eight conditional skips and 379 Swift Testing cases. There were no failures. The final 832 heading correction passed 20 focused XCTest cases and both foreground walkthroughs. The mounted regressions cover row identity, recorded and updating action policies, independent selection, long names, protected paths and stable cleanup controls as the selection changes. They check that the exact path stays available after normalizing the heading.

Seven packaged 832 helper checks cover bound scans, saved-source changes, duplicates and exact review/discard. The local walkthrough measures window bounds at captured stages and checks the current layout in both appearances. Display pacing, spoken VoiceOver, and live provider and removable-device journeys have separate acceptance requirements.

[Screens and comparison](../../dist/native/Comparisons/829-832/browse-details.html) · [Checks](../../dist/native/Comparisons/829-832/checks.json) · [Finder comparison](<../../dist/Compare Apps/05 Önce ve sonra/829-832>)
