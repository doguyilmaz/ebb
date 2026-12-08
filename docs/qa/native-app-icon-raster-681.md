# Apps icon rasterization

Build **0.8.435 /681** renders application icons directly into a 128-pixel bitmap using AppKit's file icon and a private Core Graphics context. This covers the 54-point Removed apps icon at 2×. The list, grid and detail wrap the immutable bitmap without another encode or decode. A warm presentation-cache hit still displays synchronously. Overlapping cells for the same revision reuse the first presentation. Selection, ownership checks and cleanup eligibility continue to come from the app inspection.

The earlier path asked AppKit for a TIFF, used Image I/O to make a 192-pixel thumbnail, then encoded that thumbnail as PNG for the UI. A sample of the earlier process showed `TIFFRepresentationUsingCompression` waiting on additional IconServices image descriptors. The new path lets AppKit choose a representation for its final drawing rectangle. [AppKit image drawing](https://developer.apple.com/documentation/appkit/nsimage/draw%28in%3Afrom%3Aoperation%3Afraction%3Arespectflipped%3Ahints%3A%29).

## Method

The release-optimized Swift probe paired the 680 and 681 icon loaders on the same 24 locally generated app bundles. The fixture used three shipped ebb `.icns` assets. Each process started with an empty Swift cache, loaded the same ordered paths serially, materialized the images for display and retained them through the measurement. One warmup per loader preceded five alternating pairs. The clock covers the icon loop, while process CPU time and peak RSS include probe startup. These are loader measurements on this Mac with warmed system caches. Workspace speed, frame pacing and whole-app memory require separate measurements.

| Probe metric | 680 median (range) | 681 median (range) |
| --- | ---: | ---: |
| Load and display 24 icons | 1,500.7 ms (1,484.4–11,036.8) | 51.4 ms (46.8–66.4) |
| Process CPU time | 1,469.2 ms (1,437.5–1,689.3) | 29.2 ms (27.8–31.5) |
| Process peak RSS | 1,767.7 MiB (637.4–1,860.5) | 28.5 MiB (28.5–28.6) |

## Verification

- The native test selection passed 47 XCTest and 35 Swift Testing cases. The new checks compare the source and thumbnail after drawing both in the same sRGB colour space, including aspect, alpha and colour. A concurrent list and detail check verifies they share one presentation. Revision changes, reused views, cancellation and eviction retain their existing test coverage.
- In isolated build 681, the three different fixture icons appeared in List, Icons and the selected-app header. Switching to Icons, choosing Studio Spectrum, visiting Storage and returning to Apps preserved the layout, selected app and its matching icon. Removal review named only that fixture app and its exact path. Discard returned to the selected app and all 12 fixture hashes matched after exit. The owned helper released its discovery record.
- The packaged helper passed the isolated app inspection, review, reset, removal and undo checks. The prepared app passed strict deep signature verification. Build 680's Info.plist, executable and helper hashes match their previous values.
