# Helper startup and native workspace follow-up

November 24, 2026. Build 434 uses shorter initial waits for the helper process it launches and returns to 100 ms polling if readiness takes longer. Running application checks leave the main thread. Apps and Homebrew display the pending check and pause affected actions until the current result arrives. The Browse table reuses its icons and preserves the correct parent label for filenames that start with a combining character.

## Helper connection measurement

| Endpoint of measurement | Earlier runtime median | Build 434 runtime median |
| --- | ---: | ---: |
| `EngineLauncher.connect()` returns | 123.469 ms | 41.901 ms |
| First authenticated `/status` returns | 125.061 ms | 43.428 ms |

Each variant used the exact same signed 434 helper, a fresh sandbox home and an unused loopback port. An optimized Swift probe linked the respective release runtime objects. It read `ProcessInfo.processInfo.systemUptime` before `connect`, after `connect` and after `client.get("/status")`. It checked that the launcher owned the new process, the status named the fixture root, and shutdown removed the discovery record. Runs alternated order. One warmup for each variant was excluded and 12 runs per variant were retained. [Raw results](native-helper-startup.json)

The measurement covers cold helper processes with warm system caches. Full app launch, GUI frame pacing and OS cold-cache performance remain open. A prior Animation Hitches run terminated with `No space left on device`. Its incomplete trace was removed and is excluded from these results.

## Verification

Build 434 was prepared at `dist/native/Prepared/0.8.188-434/ebb.app` and passed strict deep signature verification. Its helper passed the native smoke suite in an owned home, including concurrent launch ownership, existing-engine reuse, explicit reviews and byte-for-byte restore. The first smoke run hit a full disk during fixture persistence. It passed after removal of completed build and fixture outputs.

The initial full Swift run passed 253 Swift Testing tests. XCTest ran 830 tests with seven skips and three failures in Homebrew and Duplicates visual checks. The Browse Unicode path case and the running-app coalescing case passed in that run. The Homebrew capture showed the Manage control at the expected position. The test now reads the trailing action group. Pixel checks on the Duplicates captures put the heading text within one pixel vertically at both window sizes and in both appearances. The updated comparison checks the two recognized text midpoints. The refresh test still compares the same physical ink edges before and after an update. Both titles now use the same text color with a tide checkmark marking the kept copy.

The Space Flows regression reproduces a lingering fade after a dense graph is replaced by a fitting graph while the scroll offset stays at zero. The document frame notification precedes the new graph layout. The container now refreshes the fade after the new layout and anchor restoration. The same test passes for fitting, overflowing and fitting again without a scroll event.

Build 435 included the layout and context-bar follow-ups. The full Swift run passed 823 XCTest cases with seven skips and 254 Swift Testing cases. The title bar also refreshes relative date wording at a calendar-day or time-zone change.

Build 436 adds explicit Checking status to the Homebrew application rows while a snapshot is pending. Three focused tests pass, including the cask sheet's fixed 550 × 592 point bounds across six states in both appearances. The status column shows Checking while the review action is disabled. [Light render](images/helper-startup/cask-review-checking-light.png) and [dark render](images/helper-startup/cask-review-checking-dark.png).

The signed comparison app is `dist/native/Prepared/0.8.190-436/ebb.app`. The exact bundled helper passed the native integration suite. Live 436 reached the saved Storage dashboard, measured an owned app through Apps, navigated to Browse → Documents → List and displayed the combining-character filename with the Documents parent label. The title bar retained the completed scan summary across those views. All six fixture file hashes matched after quit and the isolated app and helper exited. Earlier comparison builds 433–435 are available alongside 436.

Cleanup removed about 8.0 GiB of allocated temporary build, fixture and trace files and one clean detached QA worktree. The two T3-managed worktrees were left in place. One contains 125 modified files.
