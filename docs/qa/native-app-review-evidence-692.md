# Keep app and service evidence with the removal review

Build **0.8.446 /692** carries the observed matching application and service configuration from the selected app's inspection into **Outside this review**. The proposed paths, kept reasons and exact eligibility checks continue to come from the same inspection.

| Build 691 | Build 692 | Why |
| --- | --- | --- |
| The review showed the protected preference path and a reason that another installation may use it. | The same row names the matching app. **Show evidence** opens the identifier, exact installation path and relationship. | People can identify the other installation before deciding what to remove. |
| A retained plist showed a path and reason. | The row shows the observed service label alongside its reason. **Show evidence** opens the configured program, scope and any competing plist recorded by the check. | The person can see what the configuration references without leaving the review. |
| Search matched the excluded path and reason. | Search also matches the stored app name, identifier, app path and service fields. | The visible exclusions can be found by the evidence the user already knows. |

The app match describes the relationship observed by the catalogue. The structured fields are optional for earlier helpers and describe locations outside the plan. Removing from the Apps review continues to require the separate measured and revalidated proof. The generated TypeScript declarations carry the same optional fields.

## Scope cost

The projection sorts normalized targets once, finds descendants at directory boundaries and checks ancestor prefixes by exact path. Tests compare it against the earlier overlap predicate for roots, ancestors, descendants, same-prefix siblings and Unicode paths. A row matching an exact item already in the plan is still excluded from the outside list.

Go benchmarks ran five samples per implementation on the Apple M2 Pro. Both fixtures check the full number of output locations.

| Recorded locations / targets | Earlier median | Current median | Earlier allocated bytes | Current allocated bytes |
| --- | --- | --- | --- | --- |
| 32 / 4 | 16.57 µs | 15.49 µs | 23,384 B | 11,848 B |
| 513 / 256 | 3.97 ms | 0.27 ms | 8,548,521 B | 150,984 B |

These numbers measure scope construction in memory, including output allocation. Disk walking, UI presentation and whole-app memory were outside this measurement.

## Signed macOS verification

Builds 691 and 692 used isolated Demo homes with two installed fixture apps sharing a bundle identifier. The chosen Harbor Studio app also had a preference file and a LaunchAgent whose program pointed inside the other installation, Harbor Archive. Both versions prepared one unapproved action for the exact Harbor Studio bundle. The preference and plist were kept.

The 691 outside list showed both protected paths and their reasons. The 692 dark trial displayed all evidence inline, with the second row below the first screen. The final 692 light replay showed both rows at once. Opening the plist's **Show evidence** revealed Harbor Archive's exact path and the configured `FixtureWorker` path. Searching for `FixtureWorker` left only that plist visible. Returning to the review retained its single intended target. Both reviews were discarded without approval. All nine file hashes matched in each fixture, and the helper ended without pending reviews, operations, Trash contents or a global scan.

The final focused run passed 150 XCTest and four Swift Testing cases. The opt-in Left behind integration passed separately against the bundled helper, including exact data-only Trash and byte-for-byte Undo on fixture files. The packaged app inspection and bound-source checks passed. The Go suite passed all 30 tested packages, with additional race coverage in app, clean and server, and `go vet` passed. The web declarations passed TypeScript checking and all 91 web tests. The 691 executable, helper and Info.plist fingerprints matched.
