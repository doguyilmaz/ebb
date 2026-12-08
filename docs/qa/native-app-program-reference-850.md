# Find installed-app LaunchAgents by configured program

Build **0.8.604 / 850** adds the bounded per-user LaunchAgent program search to the live Apps file check. Build 849 read differently named plists for label conflicts or earlier app locations. It skipped a live program reference when the name failed the ordinary app matching rules. The focused Darwin fixture reproduced the omitted file before the change, and the signed 849 workspace omitted both test plists.

Pearcleaner's search locations include the account LaunchAgents directory. The reviewed Mole revision reads expected names first, then checks the configured program of other plists. ebb uses that relationship to discover the file. A plist with an independent label stays visible under Background helpers and Kept even if it invokes an executable inside the app. A file can be explicitly selected once the existing private label, executable, plist, account, sharing and conflicting-definition checks agree. It is excluded from initial and bulk choices. [Pearcleaner source](https://github.com/alienator88/Pearcleaner/blob/7724df7111bff82ae243301cf701992ef05ecf19/Pearcleaner/Logic/Locations.swift) · [Mole discovery](https://github.com/tw93/Mole/blob/ea27f4ea30e5c7f0948cbd6516ba9bed439614e8/lib/core/app_protection.sh#L1782) · [Mole final check](https://github.com/tw93/Mole/blob/ea27f4ea30e5c7f0948cbd6516ba9bed439614e8/lib/uninstall/batch.sh#L843)

The reused discovery pass has a separate budget for up to 256 additional plists and 1 MiB of content. It checks only the configured per-user directory. Unavailable or ambiguous evidence remains visible with its reason where a relationship can be established. Selection, approval, current service verification and Trash still use the original exact-file guard. The native file detail explains the path reference and shows the inclusion action only when the server offers a verified file.

## Verification

- The Darwin fixture verifies the newly found path as its own measured scope. Its injected service runner checks the exact label, configuration, invocation and domain. The single-file result preserves the app and preferences and recovers the original plist bytes through Undo.
- The signed helper's installed and absent-app probes passed 18 and four checks. They refuse the independently labelled scheduled job, a configuration pointing at another app, a changed program and a new conflicting label. The exact verified plist moves to the isolated Trash and returns byte for byte. The two fixtures preserve unrelated files and create no global scan.
- The foreground app starts with only the bundle checked. The scheduled job stays in Kept and Command-I opens the exact label, program and explanation. After unchecking the bundle and checking the verified plist, the helper confirms one unapproved Trash item and no operation. Discard keeps the check and the native file list in place. The foreground replay used a local test profile, without registering a service.
- The 414-point evidence panel renders its location, retained reason, service label and program in both appearances. All 62 focused Swift tests, 30 Go packages, and Apps, app and server race suites passed. The release bundle passes strict signature verification.

## Cost of the additional search

Seven alternating pairs used two locally signed helpers on the same Mac14,9 with macOS 26.7.1 and warm filesystem caches. Each owned home contained one app, two program references and 128 unrelated plists. The clock starts at the private inspection request and stops when the report is ready. The 849 fixture reports zero LaunchAgent rows. The 850 fixture always reports one measured and one kept row. Every unrelated entry stays outside the result.

| Measurement | 849 median (range) | 850 median (range) |
| --- | ---: | ---: |
| Inspection time | 17.66 ms (7.11–44.00) | 149.46 ms (123.16–245.46) |
| Helper CPU | 13.76 ms (9.47–17.83) | 158.36 ms (136.00–199.96) |
| Immediate physical footprint | 11.84 MiB (11.03–12.81) | 12.64 MiB (11.78–13.33) |

The broader read adds measurable latency in a crowded LaunchAgents folder. Reducing repeated metadata work while retaining per-file and parent identity checks remains open. The timings cover ready reports on an owned local fixture. Foreground latency, real service sessions, system-level helpers and wider Pearcleaner/Mole coverage are still open.

[Native comparison](../../dist/native/Comparisons/849-850/comparison.html) · [Installed-app checks](../../dist/native/Comparisons/849-850/app-smoke.json) · [Earlier-app checks](../../dist/native/Comparisons/849-850/absent-smoke.json) · [Raw paired measurements](../../dist/native/Comparisons/849-850/app-cost.json)
