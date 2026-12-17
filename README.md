<p align="center"><img src="assets/brand/icon-spectrum-1024.png" width="128" alt=""></p>
<h1 align="center">ebb</h1>
<p align="center">See where space goes. Decide what stays.</p>
<p align="center"><a href="https://ebb.doguyilmaz.com">ebb.doguyilmaz.com</a></p>

ebb is a native Mac app for finding what takes up space and reviewing what you could remove. Scan your Mac or a folder you choose, explore its largest files and see what would happen before you confirm a cleanup. Scan data stays on your Mac. ebb supports Apple silicon and Intel Macs running macOS 12 or later. The command line, MCP server and local web window use the same engine and background service.

## Install

Install the app and the `ebb` command with `brew install doguyilmaz/tap/ebb`. To update, quit ebb and run `brew upgrade doguyilmaz/tap/ebb`.

For a manual install, choose the DMG for your Mac in [Releases](https://github.com/doguyilmaz/ebb/releases/latest). Use `arm64` for Apple silicon or `x86_64` for Intel. Check **Apple menu → About This Mac** if unsure. Open the DMG and drag `ebb.app` into Applications. Open ebb, choose a location and click **Start scan**.

## Start

Opening ebb.app starts the native interface. Homebrew links the command inside the app. In an interactive terminal you can choose how to open ebb.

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

## What it finds

- **Caches that rebuild themselves:** npm, Bun, pnpm, Yarn, Cargo, Go, Gradle, CocoaPods, pip and more. Also browser caches and the build folders of projects untouched for months.
- **Xcode:** DerivedData, archives, device support, unavailable simulators, old runtimes and docsets.
- **Other tools:** Docker data, old IDE versions, logs, installers in Downloads, Trash on other volumes and local snapshots.
- **Apps:** what each app keeps in your Library and what removed apps left behind.
- **Your files:** duplicates and the largest and oldest files.

Each finding says why it is there, what removing it costs, how safe it is and how to remove it (the tool's own command when there is one). The window adds:

- the disk as a sunburst, treemap, list or file table;
- what changed since yesterday, last week or last month;
- where space comes from and which packages your projects share.

## Safety

- **Plan first.** Every cleanup is a plan before anything happens. Each item shows its action (Trash, delete, the tool's command or a manual step), its size, its safety and anything blocking it.
- **What it never touches:**
  - anything outside the scanned folder;
  - protected paths: system folders, the top-level home folders, Keychains, iCloud and other cloud storage folders and your protect list;
  - anything that changed since the plan was made;
  - an app while it is running.
- **Undo.** Your own files go to the Trash. `ebb undo` puts them back. `ebb ops` lists everything ebb did.
- **No root.** ebb refuses to run as root.
- **Agents can only plan.** An AI agent can make a plan, but only a person approves it, in the window or with `ebb approve`. Plans made only of rebuildable caches are the exception.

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

Every command takes `--json`.

## AI agents

`ebb assistant install` gives AI tools the ebb skill and registers `ebb mcp`, through [lockstep](https://github.com/doguyilmaz/lockstep) when it is installed. Agents can scan, read findings, explain any path and plan cleanups. When the window or the service runs, agents share its scan and their plans appear there for approval.

## Hosted window

[ebb.apps.doguyilmaz.com](https://ebb.apps.doguyilmaz.com) runs in your browser and talks to ebb on your own machine. The Mac app's `ebb open --web` opens an allowed website through a one-time link. It stays connected after that. Use Chrome, Edge or Firefox. Safari users can run the standalone CLI's local web interface. To host your own copy, see [docs/DEPLOY.md](docs/DEPLOY.md).

## Files

- `~/.local/state/ebb`: the last scan, history and the operation log.
- `~/.config/ebb/config.toml`: settings.
- `~/.config/ebb/rules/*.toml`: your own rules, the same format as [rules/](rules). ebb always asks before acting on them.

## Not done on purpose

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
