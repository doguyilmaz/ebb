# Return to the package from Homebrew status

The workspace status link used to open Homebrew with whichever package was last selected. A running update could therefore be named in the footer while the inspector showed a different package.

Build `0.8.426 /672` opens the exact package named by the active status or unread result. The status keeps the phase or outcome readable before the package name truncates. A package that is still in the list is revealed once. If an updated package leaves the Updates filter, its verified detail remains open and **Show in list** offers an explicit filter change. Catalog-wide operations still open Homebrew without selecting a package.

## Verification

- All 55 focused XCTest cases and 53 Swift Testing cases passed. A mounted 1050-point workspace checks the footer's phase and result with a 216-character package name. The selection test covers a mismatched target, one-use reveal, a superseded selection and a verified package outside the active filter.
- In the signed nonshipping native fixture, an update of `aurora-tools` was held at the command phase. The operator selected `boreal-linter`, opened Settings and clicked **Updating · aurora-tools**. The original row and its inspector came into view. Repeating the detour and then completing verification produced **Updated · aurora-tools** in Settings. That button reopened the 2.0.0 result from 1.0.0, with **Updates** still selected and only `boreal-linter` listed. The footer result was acknowledged after landing.
- The interaction fixture changes its own in-memory inventory. This replay covers the native workspace route and leaves actual Homebrew subprocess timing, running VoiceOver, and management operations against installed packages to separate checks.

The prepared `0.8.425 /671` and `0.8.426 /672` applications both passed `codesign --verify --deep --strict`. Build 672 occupies 52.13 MiB on this volume. It is stored in `dist/native/Prepared/0.8.426-672/ebb.app`.
