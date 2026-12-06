# Show the exact installation in app removal review

Build **0.8.501 /747** puts the app name and its recorded bundle path beside the outcome in the native review. The path stays in view on **Outside this review**. The copy button uses the full recorded path, including any portion elided on screen. The earlier location of a removed application carries its own label.

| Before | After | Why |
| --- | --- | --- |
| The app name appeared in the header. The bundle path was available through hover. | The bundle path appears under the name with a copy action. | The same-named installation on another volume is visible even in a data-only review. |
| A blocked bundle and an intentionally data-only review showed the same app outcome. | A blocked removal has its own warning. The specific reason remains in the plan and is available from the header. | An attempted removal can leave the bundle in place while other planned items are still reviewable. |
| The label for a missing application appeared under the generic cleanup title. | **Review files left behind** titles the sheet, and **Earlier installation** identifies the recorded location. | Another installed copy can have the same name. |

## Compare builds 746 and 747

In **Apps → Library**, prepare a data-only review for an app with another installation of the same name. Check the location, the status above the scope buttons and how the header holds its position when switching to **Outside this review**. The comparison uses mounted AppKit sheet captures from the same test fixture in light and dark appearance. The single-item scoped sheet grew from 474 to 502 points to fit the additional line. A large review still fits the existing 640-point sheet. [Open the comparison](../../dist/native/Comparisons/746-747/review.html).

## Verification

The new render assertion reproduced the hidden path for both installations and in both appearances on the previous source. The final run passed 35 XCTest and nine Swift Testing cases. It checked the distinct locations, the result of each app state and the protected view's own search. A pixel comparison held the app identity region steady across scope changes. The keyboard replay verified that Return in **Outside this review** sends no approval or execution. Returning to the proposed items restored the list and its visible scroll position.

Both prepared bundles passed strict local signature verification. Each packaged helper passed the same 17 inspection, review, Trash, exact Undo and configuration reference checks, plus four checks against an earlier app installation. The fixtures used isolated homes and were removed after the helpers exited. [Packaged replay details](../../dist/native/Comparisons/746-747/packaged-checks.json).

The new header uses the recorded scope on inspection-backed reviews. Earlier plans can carry only the app name. Spoken VoiceOver and physical trackpad acceptance remain open.
