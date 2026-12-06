# Steam library evidence in Apps

Prepared build **0.8.554 / 800**.

Apps checks the default Steam library and can follow the account’s `steamapps/libraryfolders.vdf` to other libraries. The supported index layouts are numbered paths and numbered blocks. A modern block has to list the exact Steam app ID. An indexed library needs its own matching manifest before Apps shows the corresponding game folder. An additional library can be on the account’s home filesystem or a verified local mount under `/Volumes`.

When two distinct manifests match, App details directs the user to Storage in Steam and leaves the game path unset. A missing or unreadable indexed location is shown as a partial check. The shortcut retains its own measured size and is the only Steam object eligible for the app’s Trash review. App details continues to direct game and save management to Steam. [Steam Support on library folders](https://help.steampowered.com/en/faqs/view/4BD4-4528-6B2E-8327)

The read follows a single manifest filename per candidate library, with limits on entry count and metadata bytes. The helper rechecks the manifest, index and mounted volume identity before presenting evidence. Symbolic links, known cloud locations, unmounted paths and network mounts under `/Volumes` cannot supply a verified match. These observations never become selectable removal locations. No game directory is scanned for size or content.

## Verification

- All 1,388 Go test results passed, with a separate race run for the Steam tests. Fixtures cover direct app IDs, wrong IDs, legacy entries, conflicting and over-limit indexes, symlinked folders, and a cloud-root candidate. The application inspection checks removal eligibility independently from Steam evidence.
- 29 native tests passed. The mounted 450 × 390 App details panel was checked for the readable conflict, partial-check and no-match messages, and the absence of a game path in those fixtures. Earlier checks retain their dated label and existing game evidence.
- The helper embedded in the signed bundle covered a home-filesystem library, a second library on a mounted APFS image, conflicting matches, ejection and reattachment. Seven attempts to select the index, manifests, game folders or save files were refused. The one-item plan moved only the fixture shortcut to Trash. Undo restored it, and all seven recorded file hashes matched. No global disk scan was created. The packaged app inspection, review, reset, Trash and Undo smoke suite also passed.

The recorded cases use synthetic Steam metadata and a local APFS image. Steam installations without a shortcut, shared game sizes, other custom root conventions, and game and save management remain open.

[Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/799-800>)
