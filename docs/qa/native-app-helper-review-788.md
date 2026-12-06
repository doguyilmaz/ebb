# Carry background helper evidence into the removal review

Build **0.8.541 /787** showed the checked service label and configured executable in Apps file details. The final review still reduced the selected LaunchAgent to a filename and generic instructions. Build **0.8.542 /788** labels it as a background helper in the review and shows the exact recorded label and program in Details. Cleanup history preserves both fields as recorded evidence.

The installed-app review says the matching service stops if it is registered, and Undo restores only the file. The earlier-installation review says the configuration can move only while the service remains unregistered. With one selected helper, the complete condition and the confirmation controls fit at the same time in both appearances. Current reviews still require their existing private inspection proof and explicit approval. Older records can open without the optional service label.

## Verification

- The signed 787 helper fails the new contract assertion on the missing selected-helper evidence. The 17 signed 788 helper checks use a disposable home and verify the exact review, saved review, Trash receipt and byte-for-byte Undo. A mismatching program and a second plist with the same label exercise the existing refusal paths. Both bundles passed strict local signature verification.
- The Darwin tests use controlled registration and stop responses for the installed and earlier helpers. They verify the recorded evidence, that an ineligible service stays out of the review, that late changes refuse the operation, and that measurement and presentation fields grant no authority.
- All 30 Go packages passed with a physical `/private/tmp` test root. The focused helper and receipt races passed. With the default macOS temporary path, unrelated whole-folder review fixtures fail verification. A 787 source overlay reproduces both the application and HTTP failures. The difference between the path spellings remains open.
- The 80 Swift tests cover the review, Apps inspection, search and history. Mounted windows verify both decisions and exact evidence in light and dark, including the full condition visible without scrolling on the single-file review. The test compares the complete program and service strings and decodes an older record without either field. No real registered user service was stopped. Spoken VoiceOver and physical frame pacing were outside these checks.

[Light and dark captures](../../dist/native/Comparisons/787-788/helpers.html) · [Packaged helper checks](../../dist/native/Comparisons/787-788/package-788.json) · [Finder pair](<../../dist/Compare Apps/05 Önce ve sonra/787-788>)

[Build 789 resolves the whole-folder review failure for short macOS paths.](native-cleanup-directory-alias-789.md)
