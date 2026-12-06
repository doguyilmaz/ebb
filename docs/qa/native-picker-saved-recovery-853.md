# Recover the saved scan location from the chooser

Build **0.8.607 / 853** keeps the saved scan’s name and path in the chooser when its original location is unavailable. The detail pane offers a connection check and a return to the saved scan. While inspecting another source, **Saved scan** switches back to that detail and clears the alternative selection and its prepared scan. A recognized remount offers an explicit **Rescan location** action. Its handoff retains the same connection and saved snapshot through dismissal.

The picker now requires the background service to confirm directory read access at both selection and final confirmation. Custom and protected-folder intake require that same response before settings or scan requests. A recovery check for an unavailable saved location requires the original identity and positive read confirmation. A metadata-only success leaves the prior diagnosis in place. Fresh location requests retire in-flight confirmations before refreshing the list.

## Verification

- The focused run from the final source passed **50 XCTest and 66 Swift Testing cases**. Coverage includes missing or negative read confirmation, earlier snapshots and drafts, custom protection intake, retained picker geometry, late responses and remount admission.
- The signed 852 build opened a generic chooser for both missing-source fixtures. In signed 853, a local directory in an isolated CloudStorage namespace shows the missing saved root and pauses Scan location. The replay visits an alternative folder, opens the saved-source detail again, restores the exact original directory, checks its connection and returns to the saved scan. The recorded snapshot and payload identity, modification time and digest stay the same.
- The APFS disk-image replay detaches the original disk and returns it under a different device assignment. The chooser retains the saved snapshot through the missing and remounted states. The explicit rescan binds the returned disk and discovers the added test file. The earlier file preserves its identity, modification time and content, and there are no cleanup operations. Both images used by the replay are detached at the end. Each chooser stays 740 × 548 points. The cloud run uses light appearance and the disk run uses dark appearance.
- The prepared app passed strict signature verification and all seven packaged-helper checks, including replacement refusal, the bound duplicate search and mixed review discard. An isolated launch smoke also mounted the empty workspace with the packaged helper.

The replays use local fixtures with synthetic Accessibility input. Real Google Drive, Dropbox, MEGA and iCloud account transitions, physical removable disks and Network volumes still need independent coverage.

[852–853 screenshots and reports](../../dist/native/Comparisons/852-853/comparison.html)
