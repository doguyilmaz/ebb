# Keep the open file and the cleanup selection separate

Build **0.8.514 /760** shared one row between Finder navigation and cleanup. Inspecting a file outside the current selection replaced the review action with **Add to cleanup**. The client also accepted path details and age distributions without verifying the path returned by the helper.

Build **0.8.515 /761** groups Finder, folder navigation, and the exact path copy beside **Location**. A fixed selection bar below the heading shows which Browse items and Clean up suggestions are ready to review. With another file open, **Add this file** is a separate choice. **Review selected** preserves the existing selection. The current file's removal protection still applies when that file is a selected item.

The native inspector requires exact recorded paths for both file details and folder ages. A wrong detail on first open presents a retry. A failed refresh retains earlier details for reading and closes live actions. The current connection must own the evidence before it can be used for live navigation or cleanup.

## Verification

- The 760 controls reproduced three regressions. An unselected detail could not open the existing draft, and the inspector accepted a different file's details and a different folder's age result.
- 75 focused XCTest cases passed. Mounted light and dark controls cover the 560-point compact sheet, a long filename, stable selection and location positions, and recovery after read failures. The existing wide-window check caught an early layout that placed the review action too far from the location. The final selection bar passed the same check unchanged.
- Full XCTest completed 1,191 cases with zero failures and seven environment-gated skips. The first combined run on the final layout surfaced an older test that counted requests before a repeated mount check could finish. After correcting that test to await and verify the intended metadata-only check, all 360 Swift Testing cases in 65 suites passed serially.
- The final prepared bundle passed strict signature verification. In an isolated live app, Spotlight opened `Selected evidence.mov`, then `Unselected inspection.pdf`. **Review 1 selected** proposed only the first file. Discard restored the open detail. The folder inspector showed the age buckets, and **Browse folder** returned to the `Inspection` folder with the earlier selection still present. Two fixture files and both saved-scan files were checked after shutdown. The helper recorded zero operations.
- Seven checks passed against the final packaged helper, including exact path inspection, mixed review discard, source identity, scan/rescan and duplicate search.

[760 and 761 visual comparison](../../dist/native/Comparisons/760-761/browse-detail.html). The mounted comparison verifies positions and spacing using synthetic detail data. The live replay verifies enabled actions using an actual matching helper response.

The expanded finding route, complete keyboard and VoiceOver traversal, and foreground frame pacing remain open.
