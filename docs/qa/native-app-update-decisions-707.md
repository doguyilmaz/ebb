# Find app updates by the decision they require

Apps → Updates now offers the same Reported, Reviewable and Needs attention scopes as Homebrew. The counts describe the Homebrew-managed app inventory, and the search still narrows the selected scope. Changing scopes keeps an explicitly opened app in the inspector. **Show in list** can return to the exact app in All managed apps.

The package row and inspector use the same status and tint. A blocked update names its reason at the top of the version card and keeps guidance in the action footer. A reviewable package with its own updater retains that information and remains reviewable. Active or historical package outcomes keep their own status. The package type moved next to the token so the version card can fit a longer status beside Full versions.

The Library link observes Homebrew’s inventory state. When a result needs verification it opens the current app’s Homebrew details. The review action checks both the package and the executable captured by the source link, so an old action cannot follow the same package identifier and metadata into another installation.

## Verification

- The mounted workspace retains its list frame across loading, work, errors and filtering at 900 and 1112 pt in both appearances. The blocked fixture renders all three scope labels, a matching row and inspector status, the app path and the checksum guidance. It keeps the inspected app open after switching to Reviewable. The Library fixture verifies that a pending inventory check changes the review link to Homebrew details.
- The 115 focused Homebrew and Apps Updates cases and 11 related app Library cases passed. Strict verification of the prepared bundle and all six signed-helper smoke scenarios passed. Tests used controlled Homebrew responses. Foreground interaction and frame pacing were outside this measurement.
