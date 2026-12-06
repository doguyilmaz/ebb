# Rescan a disk that reconnects under a new system identity

Two owned APFS images reproduced a removable-storage recovery gap in signed build **0.8.581 / 827**. After the original image returned at the same path under a different BSD device, the volume UUID, directory inode and generation matched the earlier observation. The service reported the same generic change as a different image. The saved scan and original payload were unchanged.

Build **0.8.583 / 829** distinguishes a new device assignment with matching saved location fields from a missing or different location. Storage and Scan details offer **Rescan this location**. The saved results remain readable before the user presses it. The action captures the current identity and starts a full bound scan. The older identity remains insufficient for a live scan or cleanup approval. If the saved snapshot changes while the capture is in flight, the request stops before starting a scan. The diagnosis covers the observed identity fields. Physical equivalence between cloned volumes remains unverified.

The signed helper kept the saved tree and old binding intact through absence and replacement. When the original image returned with another device assignment, its old cleanup review could not be approved and its old identity could not start a scan. An explicit selection returned the full current identity, and a full scan using that identity saved a new result. Requesting that selection for the different image was refused. The fixture bytes matched and no cleanup action ran.

In the signed foreground replay, Storage kept the one-file saved scan through detach, replacement and reattachment. The rescan button appeared for the returning image. A full scan started on button activation and found the second authored file. The original file retained its digest, and the window kept its bounds. Checks cover the default dark window at 1380 × 900 and light at 1200 × 792. Appearance was verified from the captures.

All 30 Go test packages passed. The server and storage race suites passed. The focused native run passed 63 XCTest and 29 Swift Testing cases. The seven packaged-helper checks also passed.

On the current host, a root-only File Provider discovery found one entry under the system CloudStorage namespace. The provider returned a permissions refusal for metadata. The catalog preserved the entry as access needed, unavailable for selection and protected from cleanup. The probe observed no child files and started no scan. Provider-account access, online-only content transitions and physical removable hardware still need independent verification.

[Storage captures and evidence](../../dist/native/Comparisons/827-829/reattach.html) · [Verification records](../../dist/native/Comparisons/827-829/checks.json) · [Finder comparison](<../../dist/Compare Apps/05 Önce ve sonra/827-829>)
