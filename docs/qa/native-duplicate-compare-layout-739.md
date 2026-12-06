# Stable Compare header and copy viewport

Build **0.8.493 /739** gives per-copy size and estimated savings a shared trailing edge in a fixed native readout. The review button keeps its position when a copy enters or leaves the draft. The copy header distinguishes the keeper action from the location controls, and the narrow layout keeps both file captions the same width. The native copy list fades its bottom edge only while a row extends beyond the viewport. The fade passes clicks through and disappears when the last row fits.

The original 738 screenshots showed both `Keep this` and `Location` at 760 points in dark mode, even when the crop’s recognition result omitted `Keep this`. The earlier estimate test also conflated glyph bounds with the layout edge. The revised checks keep visual text assertions, verify native field alignment and compare the pixels of the unchanged controls after toggling `Review copy`. The viewport and keeper/extra-file selections are checked across the same change.

To compare, open **Duplicates → Exact copies → Compare** and use a group with four copies of a long filename containing Turkish and Japanese characters. Toggle **Review copy**, change the keeper, and expand the comparison. On a short panel, scroll to the last row and check that it remains readable as the fade disappears. [Before and after at matching sizes](../../dist/native/Comparisons/738-739/compare.html).

## Verification

The 760, 852, 952 and 1064 point layout fixtures passed in light and dark. The result-filter fixture checked the shared vertical baseline between the rail and detail headings. The fade test checked hit-testing and scrolled the last row into view. The two formerly failing 737 and 738 cases passed on the final source, together with 184 other XCTest cases and three Swift Testing cases. The Go run passed all 30 packages with tests. An optional authored universal binary was unavailable to its XCTest fixture.

The package passed strict signature verification. The separate native integration against its bundled helper passed PNG and PDF previews, keeper review, Trash and Undo using owned files. Layout captures were produced by mounted native views. The integration did not launch or register the desktop app.
