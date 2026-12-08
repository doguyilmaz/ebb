# Refresh Available disks when macOS reports a volume change

In **0.8.539 /785**, Settings → Connections keeps a disk row enabled after that disk is ejected. The row remains listed until Refresh available disks is used. A different disk attached at the same mount point also takes a manual refresh to appear.

Build **0.8.540 /786** invalidates the displayed list when macOS reports a mount, unmount or wake. Visible Connections reads fresh disk metadata. The last rows stay visible with **Checking disks…** and disabled actions until that finishes. A failed read keeps them with **Refresh needed**. While Connections is hidden, the event retires the snapshot's action ownership and the next visit reads fresh metadata. A retained response or click cannot start a scan after a newer event or use a different disk from the current reading.

## Verification

- The signed foreground comparison used two separate disposable APFS images mounted at the same path. In 785, the first ejected row remained visible and the replacement required a manual refresh. In 786, both ejections removed the row and the replacement appeared automatically. The 1380 × 900 window bounds matched at the observed checkpoints. The 32 saved scan and fixture files retained their fingerprints and the helpers exited.
- The held-response test rejects the earlier reply after a new inventory and refuses a captured command from the first reading. The hidden state produces no disk read. A failed refresh preserves positions and exposes a retry path. Mounted cards at 326 and 522 points keep their viewport geometry through refresh and failure in both appearances.
- All 38 focused XCTest and 25 Swift Testing cases passed. The packaged helper passed seven checks for bound scans, rescan, independent duplicates and read/review scope. They include matching-source recovery, refusal of a replacement, preservation of previous results and explicit fresh selection. Both bundles passed strict deep local signature verification.

The foreground captures use the dark appearance and APFS disk images. Physical removable media, network disconnects without mount events and real provider transitions remain open. Refreshing this list is a metadata read.

[Live comparison and appearance captures](../../dist/native/Comparisons/785-786/connections.html) · [Foreground verification](../../dist/native/Comparisons/785-786/live.json) · [Packaged helper checks](../../dist/native/Comparisons/785-786/bound-helper.txt)
