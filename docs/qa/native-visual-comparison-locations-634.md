# Recorded locations in visual comparison, build 634

The image and PDF comparison puts a **Location** action on each card. It opens the exact recorded path for that card and exposes **Copy location** through the same sheet used by exact-copy comparison. This works with the recorded path while a preview is loading or unavailable.

When two paths share trailing folders, the two captions keep the folders that distinguish the files. A wider caption can show the final shared folder as well. The accessibility label contains the full parent folder.

## Verification

- In the 852 × 470 point comparison fixture, both files are named `Coast Final.png`. Long shared folders enclose `Archive North` and `Archive South`. The earlier renders shortened both locations to the same text and both distinguishing-folder assertions failed. The updated light and dark renders show the two folders at the same height and an independent **Location** action above each preview.
- The reference image is cached. The other card receives the unavailable-catalog response and keeps its filename, location, size and modification date alongside the retry guidance.
- The two 277 × 284 point preview regions have identical pixels before and after in both appearances. This comparison covers the settled cached and unavailable states in the fixture.
- All 38 focused tests passed across visual comparison, exact duplicate metadata, comparison navigation and the recorded-path clipboard regression. Foreground sheet invocation, spoken VoiceOver and physical frame timing remain open.
- The full run passed 1,060 XCTest cases and 325 Swift Testing cases with zero failures and seven opt-in skips. The photo and ordered-PDF opt-in probes also passed against the packaged helper in separate disposable homes. The PDF run ranked 35 documents and skipped four.
- Build 634 passed strict deep signature verification and the five packaged bound-scan checks. The build 633 executables and property list matched their recorded hashes.
