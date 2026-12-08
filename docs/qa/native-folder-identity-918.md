# Opening the intended folder

Build 0.8.672 (918) keeps Browse results, caches, filter text, scroll positions and chart interactions tied to the exact folder path recorded by the helper. Two names can look identical in Finder while using different UTF-8 spellings in a saved scan or a provider response. In 917 a cached result for the first name could appear under the second. The previous folder can still stay on screen while the next read is pending. Its rows regain their actions only when their folder is current.

## Reproducing the navigation error

Two regression tests on 917 exercised successive visits to NFC and NFD spellings of “café”. They exposed cross-folder reuse in live and recorded lists, map cache hits, retained view state and acceptance of a mismatched response. On 918, each map has its own cache entry, a return visit uses that entry, and an incorrectly labelled result is rejected. The same validation covers Large Files. A native map test opens the menu on the first folder, switches to the second, then tries both menus. Only the new menu can add its exact path to the cleanup draft in Rings, Blocks and Columns.

A separate local filesystem check created three private folders and one 4 MiB file in each. The composed and decomposed folder names lived under separate parents on APFS. The third folder name began with a combining mark. The packaged helper completed a full scan and returned all twelve expected path spellings across directory, saved children, large files and tree reads. All three input files kept their initial inode, modification time and SHA-256. The same-parent conflicting spellings were exercised through the controlled service response. Live storage-provider coverage remains open.

## Filtered navigation

A live directory read previously slept for 150 ms whenever a filter contained text. Opening a folder with a saved filter, expanding the result limit and retrying an unchanged filter now start immediately. Successive edits within the same folder still coalesce. A regression test makes two edits before the first debounce finishes, then counts the actual directory requests and checks the published result.

Five debug-build trials per operation used the same one-row in-process URL protocol fixture. Opening a new filtered folder took a median 161.6 ms in 917 and 0.33 ms in 918. Expanding its request limit took 161.5 ms and 0.29 ms respectively. The interval begins at the native load call and ends when its verified rows have been prepared. Filesystem enumeration and on-screen drawing are outside this timing. [Individual observations](../../dist/native/Comparisons/917-918/directory-timing.json).

## Independent duplicate searches

A separate regression test reproduced two false acceptances when only the folder or reference file’s UTF-8 spelling differed. Build 918 checks the spelling in the request, search status, inventory and finished result. The folder chooser and saved-search commands use the same path boundaries as Browse and retain macOS system-directory aliases. Matches containing indistinguishable paths continue to open the dedicated inspection view with removal excluded.

The final focused run passed 182 XCTest cases and 44 Swift Testing cases. A separate run connected the native store to the packaged helper in a temporary home. It verified PNG and PDF previews, exact kept locations and rejection of an unapproved plan. The approved fixture review moved two extra copies to Trash. Undo restored both, and the test compared every input file with its original bytes. [Owned integration run](../../dist/native/Comparisons/917-918/folder-search.json).

## Foreground measurement

Three alternating measured launches per version used a 2,000-entry root on macOS 26.7.1. The probe focused “Filter map contents”, entered “0123”, clicked “Search file list” and verified the single matching result in each window. After the click the median first changed frame was 57.0 ms in 917 and 62.9 ms in 918. The median last changed frame in the 650 ms observation window was 204.6 ms and 187.6 ms. These capture intervals describe the window’s visible response. Accessibility confirmed the final result separately. The window bounds and fixture files were preserved throughout. [Measured launches](../../dist/native/Comparisons/917-918/filtered-foreground.json) and [probe changes for this route](../../dist/native/Comparisons/917-918/filtered-probe.diff).

A separate check used the ordinary unfiltered 2,000-entry list in the final package. Two measured launches opened Browse twice each. All four scrolls advanced, both return visits restored the previous scroll position, and all eight navigation destinations kept the same window bounds. On the two first visits the last changed frame arrived at 187.2 ms and 184.1 ms. After returning to Storage, two five-second idle samples gave median physical footprints of 59.0 MiB for the app and 10.7 MiB for the helper. Median CPU time over five seconds was 1.98 ms and 0.00 ms respectively. Longer leak runs and physical cloud-provider transitions remain open. [Navigation and resource counters](../../dist/native/Comparisons/917-918/scroll-foreground.json).
