# Resume a cleanup draft from Storage

In build 686 a first-time user could scan, open the largest folder, check a file and return to Storage. The cleanup card then showed **No suggestions**. The active selection was reachable from the window footer. Build 687 presents the selected count and its review action in the Cleanup card. **Browse files** remains visible, and automatic suggestions have a separate link when competing with a draft. A saved location that needs attention leads to location choice. Selected suggestions wait for current findings.

## Native journey

The prepared packages ran in isolated homes with four generated files and independent helpers. Light used the app's default 1380 × 813-point window on the test display. Dark used the native minimum outer size of 1200 × 792 points and added a fixture-specific automatic suggestion. Both opened from an empty saved state, fit the welcome and Storage content without an outer scroller, and retained their window size from idle welcome to settled Storage.

**Largest items → Project Archive → Review Copy.mov → Add to cleanup** recorded the exact file. Returning to Storage showed **1 item selected**. **Review selection…** prepared one proposed Trash action for the exact file. Discard returned to the card. Reopening Browse retained the folder, Rings mode and checked file.

The dark run also opened **Review suggestions** and returned to the original draft. Checking the automatic suggestion subsequently produced a two-item review. The helper admitted only the manual file to Trash and kept the top-level folder under the existing guard. Both native sessions ended with no pending reviews or operations. All four payload hashes and the two recorded scan-file hashes matched in each session.

## Automated verification and limits

All 37 focused XCTest and eight Swift Testing cases passed. Mounted checks covered held initial-scan and dashboard states, minimum and default pane widths, light and dark appearances, and a 12,501-selection case with both routes visible and stable action positions. The prepared package passed strict signature verification and its helper passed five bound-source smoke checks. Build 686 retained its executable, helper and property-list fingerprints.

The foreground checks cover the settled window and task. They do not measure compositor frame pacing or spoken VoiceOver. Public distribution and the landing-page screenshot remain open.
