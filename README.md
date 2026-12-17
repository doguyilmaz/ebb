<p align="center"><img src="assets/brand/icon-spectrum-1024.png" width="96" alt=""></p>
<h1 align="center">ebb</h1>
<p align="center">See where space goes. Decide what stays.</p>
<p align="center">
  <a href="https://ebb.doguyilmaz.com">Product tour</a> ·
  <a href="https://github.com/doguyilmaz/ebb/releases/latest/download/ebb-macos-arm64.dmg">Apple silicon</a> ·
  <a href="https://github.com/doguyilmaz/ebb/releases/latest/download/ebb-macos-x86_64.dmg">Intel</a> ·
  <a href="#commands">CLI</a>
</p>

ebb is a native disk analyzer for macOS 12 or later. Scan your Mac, an external drive or one folder. See which files take up space and review each change before you confirm a cleanup. Scans run locally and leave your files in place.

[![Storage in Orbit view shows how 14.82 GB is divided among the folders in Studio Files.](site/public/img/orbit.webp)](site/public/img/orbit.webp)

## Install

Choose the disk image for your Mac above. **Apple menu → About This Mac** shows your chip or processor. Open the DMG and drag **ebb.app** into Applications.

To install the app and link the `ebb` command with Homebrew, run

```sh
brew install doguyilmaz/tap/ebb
```

Open ebb, choose a location and click **Start scan**. Start with a folder you know to try the maps.

While ebb is open, Sparkle checks hourly for signed updates. You choose when to install. Use **ebb → Check for Updates…** to check now or turn off **Check for Updates Hourly** in the same menu. To update through Homebrew, quit ebb and run `brew upgrade doguyilmaz/tap/ebb`.

## Explore a scan

**Storage** shows the largest folders, file ages and cleanup suggestions. Open **Browse** to follow a folder into its subfolders, inspect the file list or sort large files by size. The screenshots use sample data. Select an image to see it at full size.

| Mosaic in Storage | Blocks in Browse |
| --- | --- |
| [![Mosaic groups the files in each folder into tiles.](site/public/img/mosaic.webp)](site/public/img/mosaic.webp) | [![Blocks shows nested files alongside the folder list.](site/public/img/blocks.webp)](site/public/img/blocks.webp) |

- **History** compares two saved scans so you can see what grew or shrank.
- **Apps** shows related caches, settings and background helpers. Inspect what stays on disk when you remove an app or check what a previous uninstall left behind.
- **Duplicates** compares copies side by side. Pick the copy to keep. Search separately for similar images or PDFs.
- **Clean up** explains build folders, package caches, Xcode data, logs, installers and local snapshots. Review what a tool can rebuild and what you might need again.
- **Homebrew** shows installed packages and available upgrades. **Maintenance** can refresh Finder previews or ask Spotlight to reindex a folder.

| Space flows | Cleanup review |
| --- | --- |
| [![Trace folders to the tools that use them and the kinds of data they store.](site/public/img/space-flows.webp)](site/public/img/space-flows.webp) | [![See what goes to Trash, what is permanent and which locations stay protected.](site/public/img/cleanup.webp)](site/public/img/cleanup.webp) |

## Safety

- **Review the plan.** Each item lists its location, size, action and any reason it cannot be removed. To preview a plan in Terminal, run `ebb clean --preset dev-caches --dry-run`.
- **Check what stays.** ebb protects system folders, Keychains, recognized cloud locations and paths on your protect list. It rechecks targets before acting and blocks removal of running apps. It refuses to run as root.
- **Put files back.** Items in Trash still use disk space. Open **Removed files** to restore eligible items from a cleanup while they remain in Trash. In Terminal, use `ebb ops` and `ebb undo`. Permanent deletion and changes made by external tools cannot be undone through ebb.
- **Control agent approval.** By default, an agent can run a cleanup plan without approval only when it contains rebuildable caches. See [AI agents](#ai-agents) to require approval for every plan.

## Open ebb

Open **ebb.app** for the Mac interface. With the Homebrew command you can also choose how to open ebb from Terminal.

```sh
ebb open           # choose Mac app or browser
ebb open --native  # open the Mac app directly
ebb open --web     # connect an allowed website to the local engine
ebb                # print the overview in the terminal
```

The Mac app includes the local API, CLI and background service. For a self-contained browser interface without installing the app, use the separate `ebb` executable from the `.tar.gz` archive for your Mac (`arm64` or `amd64` for Intel). Run `./ebb serve --open` from the extracted folder with the Mac app and its service stopped. Both editions use the same scan history and only one engine can own it at a time.

`ebb daemon install` starts the service at login, keeps scans fresh and warns when space runs low. `ebb daemon stop` pauses the installed service until your next login. Resume it sooner with `ebb daemon start`. To remove it from login, use `ebb daemon uninstall`.

For a notification when a scheduled scan finds new cleanup suggestions, set `notify_suggestions = true` under `[daemon]` in `config.toml`. Alerts are off by default and include no filenames. Nothing is removed automatically.

`ebb serve` runs the engine in a terminal instead, on 127.0.0.1:47340.

The first scan reads the location you choose. A check for changes can reuse the previous scan and read just the folders that changed. Use a full scan to read the whole location again.

### Full Disk Access

Full Disk Access lets ebb include protected data that macOS would otherwise skip. To grant it to the desktop app, open System Settings → Privacy & Security → Full Disk Access. Add ebb from Applications and turn it on. Quit and reopen ebb, then scan again.

For the CLI, grant access to the app or terminal that started the engine. The Full Disk Access guide shows which one to select.

## Commands

```sh
ebb scan [path]                  # the data volume or one folder (--gentle throttles I/O)
ebb findings                     # what takes space, why, how safe (--category)
ebb top [path] [--files]         # largest folders or files
ebb find <pattern>               # glob or substring over names
ebb apps · ebb uninstall <app>   # apps with their Library data; uninstall to the Trash
ebb dupes [--min 10MiB]          # identical files in your own folders
ebb clean <finding|category> [--preset dev-caches] [--path p] [--dry-run] [--yes]
ebb ops · ebb undo [op]          # what ebb did; put the last trashed item back
ebb history · ebb diff           # past scans and what grew between two
ebb report --format html -o ebb.html   # also text, json, csv
ebb note · ebb ignore · ebb protect add|rm|ls <glob>
ebb daemon install|status|stop|start|restart|uninstall
ebb approve <plan>               # review and approve a plan an agent made
ebb web allow|deny|confirm|ls    # which web pages may use this machine's ebb
```

Use `--json` for machine-readable output.

## AI agents

`ebb assistant install` installs the ebb skill and registers `ebb mcp` with your AI tools. It uses [lockstep](https://github.com/doguyilmaz/lockstep) when available. Agents can scan, read findings, explain any path and plan cleanups. When the app or service is running, agents use the same scan.

To require approval for every agent cleanup plan, set `auto_execute` in the `[mcp]` section of `~/.config/ebb/config.toml`.

```toml
[mcp]
auto_execute = "never"
```

Review a pending plan in ebb or run `ebb approve <plan>` in Terminal.

## Hosted window

[ebb.apps.doguyilmaz.com](https://ebb.apps.doguyilmaz.com) runs in your browser and talks to ebb on your own machine. The Mac app's `ebb open --web` opens an allowed website through a one-time link. It stays connected after that. Use Chrome, Edge or Firefox. Safari users can run the standalone CLI's local web interface. To host your own copy, see [docs/DEPLOY.md](docs/DEPLOY.md).

## Files

- `~/.local/state/ebb`: the last scan, history and the operation log.
- `~/.config/ebb/config.toml`: settings.
- `~/.config/ebb/rules/*.toml`: your own rules, the same format as [rules/](rules). ebb always asks before acting on them.

## What ebb leaves alone

- **Stripping app language files or thinning universal binaries.** It breaks code signatures for little space.
- **RAM "cleaning", maintenance scripts and privacy erasers.** They are not about disk space and rarely help.
- **Running as root or touching the system volume.**

## Build

```sh
make build    # bin/ebb, with the web UI (Go 1.26.11+, Xcode command line tools, Bun)
make check    # vet, tests, gofmt, UI typecheck and tests
make e2e      # the window in Chrome against a sandboxed demo home
make native   # builds the SwiftUI desktop app in dist/native/ebb.app
```

The [native macOS build guide](macos/README.md) covers local previews and distribution builds.

[API](docs/API.md) · [Performance](docs/PERF.md) · [Deploy](docs/DEPLOY.md) · MIT License
