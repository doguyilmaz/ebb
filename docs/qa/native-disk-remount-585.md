# Remounting a saved scan location

Build **0.8.339 / 585** watches for a completed mount when the saved scan is marked disconnected or unavailable. It sends a metadata-only request using the saved scan's full filesystem identity. A matching result reloads the live Browse directory with the saved map and selections still in place. A different identity keeps live actions disabled and requires a new location selection. An unreadable location stays unavailable.

Browse and Scan details offer **Check connection** when the saved location can be rechecked. This supports folders where availability changes without a macOS mount event. A new eject cancels any earlier verification, and a mount supersedes a request begun while the volume was absent. The location chooser refreshes its read-only catalog when a volume it recently marked disconnected returns. It prepares the earlier selection only if the catalog and fresh identity check still agree.

## Verification

- The signed app clone used the build 585 helper, an isolated Demo home and two owned APFS images mounted at the same path. Live Browse showed `original.txt` selected, hid the live row at eject, retained the count, and exposed **Check connection**. Checking while the image was absent kept the disconnected state.
- Reattaching the original image matched the full identity. Browse restored the checked row and ordinary scan action without asking for a scan. Detaching again with the chooser open disabled its prepared scan action. Attaching the other image refreshed the chooser, cleared its old selection, and kept Scan location disabled until the replacement was explicitly selected. Cancel returned to the prior saved scan with the original checked count and the changed-location explanation.
- The packaged helper reported an unavailable source after each eject, accepted the unchanged identity after the original image returned, and refused the other image with the saved identity. Saved result files kept their hashes. Both fixture files kept their bytes, and cleanup history and pending reviews stayed empty. The prepared bundle passed strict signature verification and the bound-scan smoke check.
- Automated checks cover unrelated mounts, a held verification retired by a new eject, a mount superseding an older manual verification, and a manual check for a saved folder without a mount notification. They also verify selection and directory-cache ownership. The full suite passed 993 XCTest and 313 Swift Testing cases, with seven XCTest skips.

These checks cover exact saved identities and macOS APFS disk images. If the OS returns a different identity for a reattached device, ebb asks for a fresh selection. Physical external devices, live provider and network transitions, and frame pacing remain open.
