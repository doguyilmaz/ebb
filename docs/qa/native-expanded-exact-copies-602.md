# Choose copies inside an enlarged comparison

Build **0.8.356 /602** adds **Show all copies** inside the enlarged Exact copies workspace when photo or PDF previews are available. The native list replaces the visible previews in their existing area and reveals the current comparison row. Rows retain the file name, distinguishing folder, date, recoverable space and the explicit Keep and Finder actions. Selecting a row changes the compared copy. Keeping a copy remains a separate action.

**Back to previews** and the first Escape return to preview inspection. The second Escape restores the regular workspace. The pair stays mounted when opening the list, so returning to the same photo pair retains the exact zoom and viewport. A new result closes the list and retires the old choices.

## Verification

- The AppKit regression opens the compared 96th row in a group of 120 same-named photos. It checks the actual viewport, the painted heading pixels, retained zoom, and that selecting another row keeps the original keeper. All 58 focused XCTest cases and all 319 Swift Testing cases passed.
- A native debug fixture exercised the actual workspace controls in two 16-step macOS replays. It opened the list, selected the Archive copy, returned to previews with Escape and checked the comparison position, then restored the regular workspace with a second Escape.
- With the signed 602 helper, the native-store smoke exercised owned folder search, guarded PNG and PDF previews, an exact-keeper review, Trash and byte-for-byte Undo. The bound-scan smoke also passed.
- Build 602 passed strict signature verification. The 601 desktop, helper and Info.plist matched their pre-build fingerprints. The live replay covered the photo list and keyboard flow. Spoken VoiceOver, live PDF list navigation and display-frame timing remain separate checks.

After the native test app and helper fixtures exited, the build scratch, fixtures and captured images were removed. They occupied 1,882,583,040 allocated bytes.
