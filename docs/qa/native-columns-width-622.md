# Browse Columns width and file sizes, build 622

Columns uses bar height for byte share. The folder columns take up to 204 points each and narrow with the available width and visible depth. The remaining width goes to the files and folders at the end of each branch. A folder whose children are too small to draw still occupies the full remaining width as a folder target.

Readable terminal bars show a right-aligned size beside the name when both fit. The amount width follows the formatted value, and the filename keeps its end when truncated. Short bars that cannot fit the text still expose the exact name and size through the chart readout and accessibility label.

## Verification

- Build 621 reproduced the width and label problem at 1112 and 1292 points in light and dark. The parent shape measured 319.75 points at the smaller workspace and 388.75 at the larger one. None of the three checked file bars displayed its size.
- Build 622's same-width renders have a 201-point parent shape, with the additional space distributed to the file bars. The tests check all three sizes, the shared right edge, each name and value frame, and the linked Contents highlight. The standard and expanded layout suite also covers allocation, unique size, age and long names.
- Dense and mixed-branch fixtures keep the expected vertical shares and exact folder and file hit targets. Resize exposes the children once their bars have enough height. Accessibility-frame tests compare the elements with the visible shape paths before and after moving the window.
- All 39 focused XCTest cases and 24 Swift Testing cases pass. The exact packaged helper passes five isolated bound-scan, saved-result and recovery checks. Build 622 passes strict bundle signature verification. The saved build 621 executable, helper and metadata match their recorded hashes.

Six alternating paired runs exercised 600 highlights and 30 folder round trips per mode. The median of the Columns highlight medians was 6.46 µs in both builds. The median synchronous folder round trip rose from 2.72 to 3.35 ms with the added size labels. Round-trip p95 varied across runs from 2.70–29.03 ms in 621 and 3.32–44.61 ms in 622 under shared machine load. The experiment measures synchronous model and view work.

## Coverage limits

Layout was checked with mounted AppKit windows and isolated fixtures. Physical trackpad frame pacing and spoken VoiceOver require separate foreground checks.
