# Explain why a scan location could not be verified

The location chooser distinguishes a directory marked online-only by macOS from a volume that fails to supply a usable identity. The first case directs the user to download the folder in Finder before choosing it again. The second offers another location. Ordinary access and metadata errors retain the generic availability guidance.

The native helper checks the same descriptor, file flags and volume identity as before. It establishes the no-materialization policy before opening the location. Detailed selection responses are opt-in, so clients that use the original request still receive the original unavailable code. A rejected selection supplies no identity or scan admission.

For a listed folder that becomes unavailable during capture, the picker keeps its name and path in view and disables Scan. The footer shows the confirmation-specific advice in its existing space. A refresh discards that advice and a new capture is required. An explicitly selected folder’s refusal is also visible from Scan details and when reopening the location picker. The previous saved location remains available when it is a different source.

## Verification

A read-only ISO-9660 image mounted from an owned file reproduced the generic 409 on build 662, even though it was connected and its test file could be read by macOS. The new helper returned `scan-location-identity-unavailable` for the same mount when the client requested a detailed reason. With the older request shape it returned `scan-location-unavailable`. Both input file hashes and the prior local `last.json` and `last.tree` hashes matched after the checks.

The 663 foreground run used Choose folder in the native Open panel and showed the correct rejected path and guidance in Scan details. Its titlebar paired the refusal with the saved local scan’s name. The 664 foreground replay named the rejected source in the titlebar, showed the exact rejected path and the separate **Check saved location** action, and retained the recovery advice on reopening the chooser. The isolated test copy used the exact packaged 664 helper. The app and helper exited, the file and saved-scan fingerprints matched again, and the ISO image detached.

Tests cover special-refusal routing, the old response contract, preparation failure before a scan request, the retained location and disabled scan in the picker, and both appearances at the real chooser size. The online-only presentation is exercised with a controlled response. No live cloud provider was mounted for this check.

All 30 Go packages passed. The walk, storage and server race suites passed. The final Swift suite passed 1,075 XCTest and 334 Swift Testing cases with seven optional XCTest skips. Both intermediate and final bundles passed strict signature verification. The final helper passed all five packaged bound-scan checks, including refusal of a replaced source and recovery after fresh selection.
