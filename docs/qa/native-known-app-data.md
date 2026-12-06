# Known app-data defaults and overlapping claims

The name-based matcher missed Chrome's nested vendor directory and VS Code's differently named data directories. A renamed-bundle fixture demonstrated both missing relationships before the change. Exact bundle identifiers now opt the stable products into a small, explicit catalog:

| Product | Related locations under the selected home |
| --- | --- |
| Chrome stable (`com.google.Chrome`) | `Library/Application Support/Google/Chrome`, `Library/Caches/Google/Chrome` |
| VS Code stable (`com.microsoft.VSCode`) | `Library/Application Support/Code`, immediate contents of `.vscode`, `.vscode-shared` (always kept) |

[Chromium's user-data documentation](https://chromium.googlesource.com/chromium/src/+/refs/heads/main/docs/user_data_dir.md) defines the macOS default and cache derivation. [Microsoft's uninstall documentation](https://code.visualstudio.com/docs/setup/uninstall) lists the Code and home data locations. The stable bundle identifiers are corroborated by [Chromium's macOS integration source](https://chromium.googlesource.com/chromium/src/+/master/chrome/browser/shell_integration_mac.mm) and [Homebrew's VS Code cask metadata](https://github.com/Homebrew/homebrew-cask/blob/main/Casks/v/visual-studio-code.rb). These sources were reviewed on 2026-11-14; no reference cleanup code is imported or run.

These are default relationships, not signature or exclusive-ownership proof. Custom data-directory overrides, other channels and other products are not inferred. The catalog does not take paths from a bundle's arbitrary metadata. Other Google products, Chrome Beta data, `.vscode-insiders` and similarly prefixed home folders stay outside these new defaults.

The location must already be a scanned directory with no denied or mounted ancestor. Symlinked default roots are not followed. Immediate `.vscode` children use the same scanned-node / folded-small-file boundary as other related data, skip symlinks and special files, and skip denied or mounted children. The existing top-level home-folder protection remains intact: `.vscode` itself is not offered for Trash. Its reviewable children are separate items. `.vscode-shared` is visible but remains manual/kept even when no other owner was found.

A second fixture exposed an ownership collision after adding a nested path: one app matched the `Google` parent while Chrome matched the `Google/Chrome` child. Exact-path-only collision detection did not mark either as shared. Parent/child claims by different installed bundles now mark both paths as kept, using ancestor lookups rather than pairwise matching. Existing exact collisions, duplicate installations and group-container protection remain.

Functional regression checks cover renamed bundles, exact identifiers, sibling/lookalike paths, deduplication, app-only scans, symlink roots, denied/mounted children, overlapping claims and the inventory-to-planner handoff. The first planner check also caught the top-level-folder guard; publishing `.vscode` contents fixed the flow without weakening the guard. The denied/mounted-child check failed before that filter was added. This is focused product validation and source review, not an independent or comprehensive security-audit claim.

Refined `0.7.3` / `227` packaged with strict signature verification. Complete Go tests, `go vet ./...`, focused apps/cleanup/detection race checks and the native integration smoke with the packaged helper all passed. The smoke used its own disposable home and removed it afterward.

Native UI QA used the separate fake home on port 47438. A full scan completed at 04:26:44 with 318 files and 12 apps. The renamed editor showed Code, argv.json, extensions and a disabled/kept .vscode-shared item. Reset opened a three-item, 12 KB review containing exactly Code, argv.json and extensions; the bundle and shared directory were absent. Go back dismissed it without running cleanup. Chrome showed exactly its support and cache roots. Caches only selected one cache root and deselected both the bundle and profile data. Both pages were visually inspected at the 1200-point minimum width in the light appearance. The QA app was closed; Preview and the installed daemon stayed running.

Focused self-review found and corrected the denied/mounted-child issue before packaging. No further actionable regression was identified in this change's source review; this is not an independent review or complete ownership/permission audit. Dark appearance for the new fixture paths and custom/channel defaults remain outside this pass.
