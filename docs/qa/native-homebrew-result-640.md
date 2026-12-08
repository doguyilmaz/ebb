# Homebrew result feedback, build 640

The operation strip keeps the outcome readable next to long package names. It distinguishes an updated package, an unchanged or different version, a missing installed version, and a result that still needs checking. The verified or observed version appears before the previous or reviewed version. **View package** still opens the exact package involved when the user is inspecting elsewhere.

After a failed installed-inventory check, Homebrew and Apps show **Verify result**. This reads the inventory and compares it with the reviewed package and installation. The earlier inventory stays visible until a new read finishes. New reviews wait for the required read. The first command and its approval are already consumed.

## Verification scope

- The Homebrew test holds validation, execution and verification on the same mounted AppKit table. It exercises a failed final read, changes the selection to a different package and verifies the original result from a fresh read. Light and dark renders cover 900 and 1112 points, including a name longer than 100 characters and a long previous version at 900 points.
- The Apps update workspace keeps the same list frame between initial, working, failed and verification states. The mounted light and dark tests check the status and retry label in both widths.
- The state tests compare unchanged, different, missing and verified versions. They also check that retries consume only read operations and that another installation cannot confirm the reviewed version.
- A failed second read remains available from the workspace footer when the user has left Homebrew. It keeps the same package and the required read.
- The final focused run passed 54 XCTest and 49 Swift Testing cases. The final full run passed 1,066 XCTest and 325 Swift Testing cases, with seven opt-in XCTest skips.
- Build 640 passed strict deep signature verification and all five bound-scan smoke checks with the packaged helper. Build 639 passed signature verification and its desktop executable, helper and metadata hashes matched the recorded values.

Homebrew commands use controlled fixtures. Live package updates and removals on this Mac, actual VoiceOver interaction and foreground frame timing remain open.

## Resource baseline

Five measured runs followed one warmup on an arm64 Mac14,9 with 32 GiB RAM and macOS 26.7.1. Each run starts a new XCTest process and executes `BrewProgressLayoutTests/testSameWorkspaceKeepsItsListDuringRealPhaseChangesAndFollowUpFailure`. The test mounts six workspace variants, advances the controlled Homebrew phases, displays a failed read, and verifies the exact package after a fresh inventory. All six runs passed. macOS `/usr/bin/time -lp` records process counters with screenshot export disabled.

| Metric | Min | Median | Max |
| --- | ---: | ---: | ---: |
| Wall time | 6.85 s | 6.98 s | 7.15 s |
| CPU time, user plus system | 6.60 s | 6.73 s | 6.89 s |
| Peak resident memory | 198.6 MiB | 201.1 MiB | 207.6 MiB |
| Peak physical memory footprint | 117.7 MiB | 122.7 MiB | 130.5 MiB |

These counters cover the debug XCTest process, including startup, AppKit rendering and text recognition. The signed app’s steady-state and peak resources, frame pacing and retained allocations over repeated use still need direct measurement.

After the test processes exited, cleanup removed 1,653,448,704 allocated bytes of temporary builds, fixtures and rendered images. Both comparison bundles remain available.
