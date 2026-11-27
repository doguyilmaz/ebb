# Wake desktop discovery when the helper is ready

Build **0.8.484 /730** wakes the native startup wait when the child process reports readiness. Previously the launcher could keep waiting until its next scheduled discovery attempt after the server record was already available.

The notification carries a fixed marker. The launcher observes pipe readability or EOF and then follows the existing record, process, port, health and token checks. An early notification or a quiet older helper still uses the bounded retry. The normal terminal output is retained for ordinary CLI invocations.

## Verification

The native tests cover a single notification waking two concurrent callers, child exit and cancellation of a silent wait. The local helper probe verifies the fixed desktop output for a newly started helper and a cooperating existing one, checks the owning process and HTTP health, and confirms ordinary terminal output and graceful record removal.

The packaged ownership probe checks a fresh and a reused helper, same and different ports, stale records, reconnection, and shutdown. The compatibility controls exercise the 729 helper directly and through wrappers with silent output or an early notification.

The signed bundle passed strict local signature verification. The Swift selection passed 34 XCTest and 11 Swift Testing cases. All 30 Go packages passed, along with the CLI, server and service race tests. The ownership probe passed five concurrent rounds in each of four configurations.

## Paired launch measurements

Builds 729 and 730 ran on the same Mac14,9 with macOS 26.7.1, local APFS and AC power. Each fixture had one warmup per build and five measured pairs. The starting order alternated. The empty fixture and the 16,800-file saved scan both used fresh app and helper processes with warm OS caches. The probe used the app's internal milestones without Accessibility polling.

| Fixture and measurement | 729 median (range) | 730 median (range) | Median difference within pairs |
| --- | ---: | ---: | ---: |
| Empty, connect to helper | 35.13 ms (31.80–77.18) | 32.05 ms (27.15–43.36) | −2.50 ms |
| Saved, connect to helper | 33.58 ms (32.09–76.72) | 35.02 ms (29.43–36.99) | +0.30 ms |
| Empty, workspace mounted | 283.65 ms (272.80–332.88) | 279.61 ms (277.77–310.20) | −4.05 ms |
| Saved, workspace mounted | 298.29 ms (285.85–336.71) | 307.26 ms (281.69–319.23) | −11.80 ms |

The longest observed helper waits fell from about 77 ms to 43 ms on the empty profile and 37 ms with the saved scan. Workspace differences varied across pairs in both directions. These samples measure process startup milestones. Physical frame timing and first-install launch on a cold system remain open. Every owned helper exited and the fixture fingerprints matched. [Raw launch samples](native-engine-launch-signal-730.json).
