# Keep a missing location in the scan chooser

Build **0.8.599 / 845** retains the name and path of a previously verified scan source even if the next location list omits it. The detail pane says **Previously selected** and offers an in-place refresh. The list still contains the sources the current catalogue reported. A specific service refusal can identify an online-only folder, denied access or an unverified disk identity in the selected source’s detail.

A list refresh invalidates the prepared scan and any confirmation already in flight. A missing source cannot start a scan or request another verification against the old catalogue. When the original comes back, a fresh inspection must match the stored root binding and the catalogue object identity. A replacement at the same path needs a new explicit selection. Sources that disappeared before any successful binding still clear their selection.

## Verification

- In a local CloudStorage fixture on 844, moving the folder out of the list cleared the title and path. The locally signed 845 replay kept both and disabled Scan location, maintained the 740 × 548 pt sheet, revalidated the returned original and left a different directory at the same path unselected. The original test file kept its SHA-256 digest. Closing the chooser returned to the first-scan screen.
- In a re-signed debug replay, two owned APFS images mounted at the same path. Detach marked the first disk disconnected and disabled Scan location. Refresh retained its details after the disk was absent from the new list. Attaching the other image triggered a fresh list, cleared selection and left scanning disabled. The original image’s test file remained intact. Both images were detached at the end.
- All 48 focused XCTest cases, three Swift Testing cases, and seven packaged-helper checks passed. The layout tests inspect the fixed footer and both appearances with a long name and path. Strict deep signature verification passed on 845.

The CloudStorage run uses a local directory. Live provider-account changes and physical removable hardware remain open. The current first-open segment still shows the system focus outline in the foreground capture.

[Live and mounted comparisons](../../dist/native/Comparisons/844-845/comparison.html) · [Packaged-helper checks](../../dist/native/Comparisons/844-845/helper.txt)
