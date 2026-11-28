# Keep the exact-copy review consistent with its selection

A duplicate review proposes moving exact extra copies to Trash. The view also names the selected keeper and any additional unchecked copies from the included matches. Build **0.8.510 /756** could open a response whose target paths matched while its action, retained list or approval state differed. A whole-match request could also open a review with an incomplete target list.

Build **0.8.511 /757** captures the expected target-to-keeper pairs and the retained paths from the same displayed result and draft used to create the request. It compares the returned file paths byte for byte. It checks the Trash action, the approval state, the exact target set, the retained set and any recorded keeper pair. A contradictory review is discarded before presentation. The check runs when a review is requested, outside the comparison and preview update paths.

Whole-match reviews from older helpers may omit the retained-path presentation fields. Their target and Trash checks still apply. Helpers that support selecting individual extras must return the complete retained set. Reported keeper pairs are always checked when present. The helper continues to check the file identity and the exact-copy proof on execution.

## Verification

The previous client opened six controlled replies with a changed action, missing or unrelated retained paths, a preapproved response, canonically equivalent text with different path bytes, or a missing extra in a whole-match review. The updated client discarded each reply and opened the matching response. A separate test sends an incorrect keeper relation while leaving the rest of the response intact. The focused suite passed **39 XCTest and 11 Swift Testing cases**. The cleanup and HTTP Go duplicate tests passed.

The native store replay used the signed helpers from 756 and 757. It exercised selected-folder search, verified PNG/PDF previews, one filtered review, exact selected-copy Trash and byte-for-byte Undo. Kept and unchecked copies retained their bytes. The 757 helper also passed seven bound-scan checks, including duplicate identity and preservation after review discard. The GUI scope is the native store and its review tests.

[Response comparison](../../dist/native/Comparisons/756-757/review-scope.html) · [Packaged verification](../../dist/native/Comparisons/756-757/verification.json)
