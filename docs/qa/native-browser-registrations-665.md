# Browser registration evidence in build 665

Build `0.8.419 /665` was signed and verified alongside comparison build `0.8.418 /664`. The available bundles are `dist/native/Prepared/0.8.419-665/ebb.app` and `dist/native/Prepared/0.8.418-664/ebb.app`.

## Discovery and removal boundaries

- Apps can discover all four default per-user Edge channels. Each row names the browser and the configured program. An exact per-user match inside an installed app starts unchecked and can be selected explicitly. [Microsoft Edge registration locations](https://learn.microsoft.com/en-us/microsoft-edge/extensions/developer-guide/native-messaging?tabs=v3%2Cmacos#step-3-copy-the-native-messaging-host-manifest-file-to-your-system).
- Documented system-wide Chrome, Chrome for Testing, Chromium, Firefox and Edge entries are kept with an all-users explanation. A sandbox or custom ebb home cannot read the real system registry through this discovery path. [Chrome and Chromium registration locations](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging#native-messaging-host-location) · [Firefox registration locations](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Native_manifests#macos) · [Microsoft Edge registration locations](https://learn.microsoft.com/en-us/microsoft-edge/extensions/developer-guide/native-messaging?tabs=v3%2Cmacos#step-3-copy-the-native-messaging-host-manifest-file-to-your-system).
- A registration pointing to a program under the exact earlier bundle path is kept with that provenance. The check reads bounded manifest metadata and does not look up or execute the previous program.

## Verification

- The reference helper returned zero Edge entries. The candidate returned four on the same owned fixture and did not include a manifest under a private browser profile. A real candidate review moved only the selected Edge Beta manifest to the isolated Trash. Undo restored that file. Seven SHA-256 fingerprints matched afterward and again after closing the desktop app.
- A signed foreground app copy opened the Edge Beta evidence from the native Apps list with Command-I. The pane showed the exact location, channel, configured program and unchecked default. **Back to app files** returned to the same highlighted row with the same bundle-only removal draft.
- Owned Go fixtures covered all five documented system registry paths and earlier bundle references. Individual system removal requests were refused, app-only preparation reported the five kept reasons, and a lookalike earlier path was ignored. Swift native detail checks covered the protected reasons and program path in light and dark appearances. That system-wide verification used substituted directories and did not inspect the machine’s real registrations.
- All 30 Go package checks and four affected race checks passed. Swift passed 1,076 XCTest cases and 334 Swift Testing cases, with seven XCTest skips. Strict signature verification passed for both comparison bundles.

The single direct inspection samples were 14.2 ms on 664 and 35.2 ms on 665, with different amounts of discovered data. This check supplies no matched throughput, CPU or memory comparison. Custom browser profiles, program paths outside the app and broader reference parity remain open.
