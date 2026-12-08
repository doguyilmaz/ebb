# Homebrew result recovery

November 25, 2026. Prepared app **0.8.245 /491**.

When Homebrew’s final inventory read fails, the workspace retains the reviewed package, installation path and requested change. Read again compares the installed version, pin state or removal outcome against the reviewed result. The previous inventory stays available until a read succeeds. Reviews and catalog refresh wait for that fresh inventory. A successful read from a different executable path identifies the installation change and leaves the earlier operation unconfirmed.

Stopping during preflight reports that the reviewed command did not start. An interruption during the command requires a fresh inventory and reports what that inventory observes. A completed command with an unreadable result keeps the named verification pending. These states use the existing operation strip and preserve the package inspector and table.

## Verification

- The focused run passed 50 XCTest and 33 Swift Testing cases. It exercised failed retries, an observed upgrade after interruption, a mismatched installation path, exact formula and cask identities, all three management outcomes and the stop-before-change boundary.
- The isolated Homebrew interaction harness linked the production UI and state. After a simulated update of aurora-tools from 1.0.0 to 2.0.0, the final inventory read failed and the inspector retained 1.0.0. The package actions and Refresh catalog were disabled. Read again showed “aurora-tools updated” and “Installed version verified”, with 2.0.0 in the same inspector even after the package left the Updates filter.
- Stopping boreal-linter during preflight reported “stopped before changes”. Version 3.0.0 stayed visible and the update review action remained available.
- The prepared 491 bundle passed strict signature verification. The 490 metadata, desktop executable and helper hashes matched.
- The full Swift run reported 903 XCTest cases with seven opt-in skips and zero failures. All 281 Swift Testing cases passed. The exact packaged helper passed the isolated native integration smoke.

The live harness uses owned in-memory data. Actual Homebrew process progress, cancellation latency and switching between installed prefixes remain open.
