# Show which cleanup selection is being checked

Build **0.8.544 /790** disables review actions and shows generic busy feedback while the service prepares a cleanup review. Build **0.8.545 /791** shows the number of requested items in the existing Clean up heading and names the item when a single finding is being checked. The list and the selection controls keep their positions. The heading uses an indeterminate native progress indicator because the preparation endpoint has no percentage.

At a 1000-point content width the fixed filters could extend past the horizontal inset. The native group picker now yields width so the filter controls fit inside the existing margins.

Cancel closes the request in the current workspace. The app waits for the response so it has a plan ID to discard if the service has prepared one. That response cannot feed a review sheet or remain in the local review queue. The checkmarks stay in place and the app never sends an approval or execution from this flow.

The displayed count describes the request at activation. Checked selections keep their cross-filter scope. The existing checks still retire work tied to a previous inspection, scan, connection or workspace visit.

## Verification

The mounted tests held a real store request at the transport boundary in light and dark at 1000 × 704 points. They checked the status and Cancel, cancelled the request, and delivered a plan that had already appeared in the queue. The client sent only preparation and discard, recovered the same checked selection and kept the same native outline and viewport frame. Both appearances retained the Options label and the four-segment picker within the narrow layout.

All 29 focused XCTest and 32 Swift Testing functions passed across Cleanup, Browse, Duplicates, connection and saved reviews. Both bundles passed strict deep local signature verification. The current packaged helper passed seven scan, mixed review, Duplicates and replacement checks. The cancellation replay used a held transport and no user files. It did not measure physical frame pacing or queue latency on a live provider.

[Light and dark captures](../../dist/native/Comparisons/790-791/cleanup.html) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/790-791>)
