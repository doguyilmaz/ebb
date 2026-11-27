# Show the whole-item review scope beside filtered locations

Build **0.8.487 /733** names the Clean up → Locations actions **Select whole item** and **Review whole item**. The footer shows the recorded counts for review and protection. The search and tabs control which rows are visible. The complete review uses the finding ID and the scan that produced it. It resolves the exact actions and paths before confirmation.

The review button checks the current inspector, scan, findings read, selection and connection before sending a request. Switching inspectors retires the previous item's action. Category reviews and the checked draft retain their own scope.

## Comparison

The fixture has one eligible location and one protected location. A search in **Protected** shows one protected row. The mounted test exercises 524-point light and 690-point dark inspectors. The comparison uses the matching dark captures. [Compare the two builds](../../dist/native/Comparisons/732-733/cleanup.html).

The 732 source failed 16 assertions covering the whole-item action labels and both counts, with one matching row and with an empty search. The 733 layout keeps the same native table and viewport through the search. The recorded counts and actions retain their bounds when the visible result reaches zero.

The transport test switches to another inspected finding with the same scan and filters. The earlier action sends zero plan requests. The current action sends one finding ID and the current scan ID, with no individual path targets. The checked draft retains its other item.

## Verification

The final run passed **31 XCTest cases and 25 Swift Testing cases**. The focused Go projection test passed. It verifies the rule-protected path, the review estimate and the blocked decision for that exact path.

Both packaged helpers scanned a sandbox with one cleanup rule for two fixture directories and a protection rule for one of them. Each prepared a bound review using the single finding and scan IDs. Each review contained one exact candidate and one blocked location. After discarding both reviews, operation histories were empty and both files retained their inodes, modification times and SHA-256 digests. The 733 bundle passed strict local signature verification and its helper passed the six bound scan and duplicate controls.

The screen was locked and asleep. The mounted view checks cover layout and request admission. Foreground pointer, spoken VoiceOver and sustained desktop resource use remain open.
