# Sidebar focus and keyboard navigation, build 618

The highlighted page follows workspace selection. The sidebar shows its focus outline after keyboard input in that window. Page changes from outside the rail leave the existing native responder to AppKit. Up and Down move through the visible rail controls without choosing a page. Space opens **More tools** with focus on **Back**. Using Back by keyboard returns focus to the earlier page. Pointer activation leaves focus to AppKit.

## Verification

- Build 617 showed a Storage outline when the fixture opened directly to Clean up. Its Quick Actions route also gave keyboard focus to the sidebar's Maintenance button. The same dark fixture's Storage button occupied the same bounds in the three measured captures. The outline-color pixel counts were 258 on the old launch, zero on the revised launch and 308 after Tab then Shift-Tab returned focus to Storage.
- The 23 focused Swift tests pass, including visible Quick Actions popover placement. The mounted AppKit regression keeps the same search field editor and selected character range through page changes into and out of the tools rail. The layout checks cover both sets of labels at the fixed rail width in light and dark, and verify that only the current set is drawn.
- A 1200-point-wide macOS 26.7.1 fixture enters the rail with Tab and Shift-Tab, reaches More with the arrow keys, opens Back with Space, then returns to the selected Clean up page with Space. Two 24-step replays pass. The live accessibility tree identifies More, Back and the returned Clean up button as the actual focus targets. The test fixture uses the shared production workspace with injected read responses.
- Two additional 24-step pointer replays pass after the interactive host became reachable again. They open and close More, enter Maintenance through Quick Actions and go back to the original Clean up page. In the live accessibility tree the two pointer rail transitions leave the rail unfocused and the Maintenance button is selected without taking keyboard focus.
- Build 618 passes strict bundle signature verification. The executable, helper and metadata hashes for the 617 comparison bundle match their pre-test hashes.

## Coverage limits

The checks cover the workspace rail on the tested macOS release. Spoken VoiceOver, frame pacing and checks on the macOS 12 runtime remain open.
