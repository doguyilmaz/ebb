# Storage scan details in the workspace

Build **0.8.358 /604** opens **More about this scan** in the current workspace. The saved source, cleanup categories and previous-scan comparison share the first view. The comparison header and History action stay visible above a long list. Short results fit in their card. The dashboard stays mounted so **Back to Storage** and Escape return to its existing layout. Keyboard activation moves focus to Back and Escape restores focus to the opening button.

The comparison still loads on demand. Refreshing an open view checks the current saved scan. A delayed answer from an earlier scan is discarded. The comparison has its own retry and preserves the existing routes to History, a changed folder and a cleanup category.

## Verification

- The final selection ran 34 XCTest and three Swift Testing cases with zero failures. At 1,112 × 704 points in light and dark appearance, the rendered test reads the first two rows of a 40-row comparison at distinct vertical positions. It checks that only the comparison scrolls, its document exceeds the viewport, and the dashboard map is still mounted. The default Storage layout tests exercised both window sizes and both map densities.
- Two consecutive Argent replays passed all 18 actions and assertions in the isolated native fixture. Both opened the details by clicking the label and found the expected 12.6 MB folder change without scrolling. Escape and the Back control each returned to the dashboard. A separate Space and Escape pass checked both focus targets through macOS Accessibility. The debug fixture used the final Swift sources and the signed helper from 604. The runner recorded the outcome and the source files, current scan and both saved history snapshots matched their initial SHA-256 hashes.
- The exact 604 helper passed bound location selection, scan refresh and source replacement refusal. The final 604 app passed strict deep signature verification and the packaged startup check for an empty workspace, 28 saved files and 16,800 saved files. The desktop executable, helper and Info.plist from 603 retained their original fingerprints.

The first dense render found overlapping rows in the proposed scroller. The final version stacks the rows explicitly and verifies their painted positions. Physical frame pacing, spoken VoiceOver and real external-provider workspaces remain open.

After quit, scratch cleanup removed 1,853,677,568 allocated bytes. The prepared 603 and 604 apps remain available.
