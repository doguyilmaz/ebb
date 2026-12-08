# Homebrew update feedback and preflight

Build **0.8.629 (875)** shows the reviewed target version and the previously installed versions while Homebrew runs the upgrade. The status strip follows the operation when the user inspects a different package. The footer takes the user back to the active package from Settings. Confirmation still waits for the final installed inventory. [Light appearance](../../dist/native/Comparisons/874-875/brew-progress-1-light-900.png) · [Another package selected in dark appearance](../../dist/native/Comparisons/874-875/brew-progress-other-package-dark-900.png)

The preflight now asks Homebrew for installed recipes of the reviewed kind. It locates the exact token and decodes and fingerprints that recipe, including undisplayed fields. A missing or duplicate target, a changed recipe, a changed installation or a running target app can prevent the command. After the approved command the service reads the whole installed inventory. This preserves the list and lets ebb report a different or unconfirmed outcome.

## Read-only measurements

On a local Apple Silicon installation, all 175 formulae and 17 casks produced the same Swift model and full recipe digest from the old and new reads. Each command ran once to warm up and five more times in rotating order. Automatic Homebrew updates and analytics were disabled. The table shows the median time and process resources for the Homebrew information command only.

| Preflight inventory | Time | CPU time | Peak RSS | Output |
| --- | ---: | ---: | ---: | ---: |
| All installed (874) | 828 ms | 710 ms | 113 MiB | 915,677 B |
| Installed formulae (875) | 676 ms | 570 ms | 103 MiB | 875,648 B |
| Installed casks (875) | 564 ms | 450 ms | 97 MiB | 40,065 B |

A separate optimized Swift probe ran the production readers on those responses. Each sample decoded the data seven times in one process, checked equality with the reviewed package and drained an autorelease pool per decode. Five alternating samples per path gave a median of **27.24 → 7.36 ms** per formula check and **27.59 → 0.51 ms** per cask check. Median process peak RSS went from **16.4 to 12.0 MiB** and **16.3 to 8.8 MiB** respectively. The CLI resource readings came from macOS time(1). These measurements cover the local inventory check. Download and installation time, whole-app memory and leaks require separate measurements. [Raw samples](../../dist/native/Comparisons/874-875/timings.json)

## Verification

The focused Swift run passed 59 XCTest and 63 Swift Testing cases. Coverage includes an undisplayed recipe change, duplicate target, same token under the other package kind, changed version, cancellation during preflight, cask application identity, progress while switching rows and an unchanged final version. Mounted light and dark workspaces at 900 and 1,112 points retain their table and scroll position across phases. Long version strings keep the target first and expose the full detail to accessibility and the tooltip.

The local comparison application passed strict deep signature verification. All 64 steps of the native interaction replay passed. It uses an injected command, visits Settings during the update, returns through the named activity in the footer and confirms both unchanged and successful outcomes. The host Homebrew installation was queried read-only. [Interaction replay](../../macos/InteractionFixtures/Homebrew/qa-homebrew-version-result.yaml)
