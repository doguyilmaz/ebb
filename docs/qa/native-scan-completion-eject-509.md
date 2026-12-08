# Preserve recovery when a scan result arrives after eject

Build **0.8.263 /509** remembers a completed unmount for the current saved location or an active scan. A newly received snapshot on that volume stays accessible as a saved result. The live scan action returns only when a metadata check confirms the new snapshot’s path and identity. A newer unmount cancels that check. Reconnecting by itself leaves the saved result visible.

The engine already verifies the source before writing the result. If the source disappears before validation, the previous result remains current. If the engine completed before the disk was ejected, the completed result can still be useful as a saved map.

## Verification

- The Swift fixture held the scan completion status, then posted the unmount notification on a background queue. The delayed snapshot stayed readable with recovery controls for a first scan, a scan started with a different saved root, and a rescan of the same root. The fixture also delivered a newer unmount while a matching verification reply was held. That reply was canceled and a later verified result restored the normal action.
- In a race-enabled Go test with an owned APFS image, the scan progress callback ejected the volume at the start of analysis. The engine returned `scan-location-changed`. The previous snapshot ID stayed current and `last.json`, `last.tree` and the snapshot index matched their pre-scan bytes. The existing targeted bound-root and scan race tests passed.
- The signed 509 app scanned the verified subfolder, showed its file in Browse List, and offered the saved Rings map after a real eject. The saved tree and metadata matched. Reattaching the image left recovery in place. Explicitly selecting the same subfolder and completing a new scan restored the normal scan action with a new snapshot ID. The file bytes matched throughout and no cleanup was recorded.
- The packaged app and the isolated clone passed signature verification. Helper hashes and unsigned desktop payloads matched after normalizing the signature segment’s allocation size. Build 508’s metadata and executable fingerprints matched. The native integration sweep passed against the prepared helper in a separate sandbox.
- The full Swift run counted 931 XCTest cases with seven opt-in skips and passed 288 Swift Testing cases.

The completion order is exercised by the controlled Swift transport and the pre-publication eject by a real APFS disk image. Physical removable media and live provider or network disconnects need separate verification.
