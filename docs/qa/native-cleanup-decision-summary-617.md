# Clean up decision summary, build 617

Clean up shows each proposed action on its own row, with a count and a matching ring segment. Permanent deletion appears first when present. Findings kept in place, guidance and ignored findings have separate rows when present. The summary also gives the number of protected locations inside otherwise reviewable findings. The main heading labels the total as recorded size. The checked view shows the estimated size submitted for review.

**Show selected** starts at the checked-items summary. Opening another item there leaves the earlier filter inspection available. **Back to filters** restores the earlier highlighted item and inspector tab along with the existing filters and checked draft.

## Verification

- The focused Swift run passed 38 XCTest cases and 40 Swift Testing cases. The mounted cleanup checks cover light and dark at 1112 points of pane width, a long multilingual title, a mixed-protection item, a fully protected item, many locations, an empty result and a disconnected source. The mixed summary puts the permanent and Trash rows on separate lines inside the inspector.
- Two consecutive 30-step Argent runs used a foreground AppKit fixture at minimum window width in dark appearance. Its accessibility tree reported one permanent, two Trash and one app-tool finding in the initial summary. The checked summary showed one of each action. The runs opened the build item's exact location, inspected a different checked cache and returned to the original path with the draft intact. The fixture supplied the findings and accepted no file-changing requests.
- The packaged helper prepared a review from two exact finding IDs and the current scan ID in an isolated local scan. The review contained the expected paths and action kinds for permanent deletion and Trash. Discard removed it from pending reviews. The installer, selected cache and unrelated document samples retained their SHA-256 digests.
- The full native integration smoke passed against the packaged helper in a separate temporary home. The test now uses the paths and root spelling returned by the helper. Before the correction, Foundation shortened a macOS path on the smoke's rescans and the helper correctly refused the previously recorded target strings outside that spelling. The fixed test verifies both targets before inducing a partial execution, then checks the receipt, the unprocessed file and exact restoration.
- The prepared build 617 bundle passes strict signature verification. The executable, helper and metadata hashes for the 616 comparison bundle match their pre-test hashes.

## Coverage limits

The summary counts findings by their recorded proposals. The review determines the exact actions and affected paths. The temporary home check exercised preparation and discard. Real app-tool execution, spoken VoiceOver and frame pacing remain open. The injected fixture initially put keyboard focus on Storage while highlighting Clean up. The normal first-use pointer and keyboard paths need separate verification for that focus state.
