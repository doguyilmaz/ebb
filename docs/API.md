# ebb local API

Base `http://127.0.0.1:<port>/api/v1` (default port 47340). JSON bodies, 1 MB limit. Every route except
`GET /health` and `POST /pair` needs `Authorization: Bearer <token>`; tokens are never accepted in a URL. The
event stream, which a browser opens without headers, takes `?ticket=` from `POST /events/ticket` (30 s, one use,
standing for the token that asked for it). Errors are
`Error {error, code?}` with a matching HTTP status. Types are defined in `internal/api/types.go` and generated into
`ui/src/api/types.gen.ts`; this table names them.

Requests are accepted only with a loopback `Host` header (`127.0.0.1`, `localhost`, `::1`), any port. Cross-origin
callers must be on the allowed origins list and paired (see Pairing).

| Method | Path | Request | Response | Errors |
|---|---|---|---|---|
| GET | `/health` | none | `Health` | none |
| GET | `/status` | none | `Status` | none |
| POST | `/scans` | `ScanRequest` | `ScanState` (202) | 409 `scan-running`, 409 `cleaning`, 409 `searching` |
| GET | `/scans/current` | none | `ScanState` | none |
| DELETE | `/scans/current` | none | `ScanState` (202; `scan.done` follows with `stopped: true`, the last result stays) | 409 `no-scan` |
| GET | `/volume` | none | `Breakdown` | 409 `never-scanned` |
| GET | `/volumes` | none | `Disk[]` (the startup disk first, scanned through its data volume, then every disk the Finder shows; scan one with `POST /scans {root: path}`) | none |
| GET | `/tree?path&depth&minShare&maxNodes` | none | `SliceResponse` | 400 `outside-root`, 404 `not-found`, 409 `never-scanned` |
| GET | `/ages?path` | none | `AgesResponse` (bytes by last-modified bucket, relative to the scan time) | 400 `outside-root`, 404 `not-found`, 409 `never-scanned` |
| GET | `/explain?path` | none | `Explain {item, findings, biggest}` | 400 `outside-root`, 404 `not-found`, 409 `never-scanned` |
| GET | `/files?path&minSize&olderThanDays&limit` | none | `FilesResponse` (stored files ≥ 1 MB, largest first, optionally untouched for N days) | 400 `outside-root`, 404 `not-found`, 409 `never-scanned` |
| GET | `/children?path&limit&small=1` | none | `ChildrenResponse` | 400 `outside-root`, 404 `not-found`, 409 `never-scanned` |
| GET | `/directory?path&q&limit` | none | `DirectoryResponse` (scanned children plus current small-file metadata, largest matching items first; limit 2000 by default, at most 5000) | 400 `outside-root`, 404 `not-found`, 409 `never-scanned`; read errors fail the request |
| GET | `/search?q&limit` | none | `SearchResponse` | 409 `never-scanned` |
| GET | `/sources` | none | `Flows {nodes, links, total}` (place → owner → kind over the biggest folders of home and of the scanned disk) | 409 `never-scanned` |
| GET | `/packages` | none | `Packages {projects, nodeModules, packages, cache, cacheBytes}` (node_modules packages across projects with copies and versions; Bun's cache per package) | 409 `never-scanned` |
| GET | `/apps` | none | `AppsResponse {apps, note?}` (apps in /Applications and ~/Applications as the last scan saw them, biggest first, each with its Library data; uninstall with `POST /plans {app}`) | 409 `never-scanned` |
| POST | `/duplicates` | `DuplicatesRequest {path?, minSize?}` | `DuplicatesState` (202; events `duplicates.progress`, `duplicates.done`) | 400 `outside-root`, 409 `never-scanned`, `scan-running`/`cleaning`/`searching` |
| GET | `/duplicates` | none | `DuplicatesState {running, progress, result, error}` (the last result survives restarts) | none |
| GET | `/duplicates/current` | none | `DuplicatesState` live activity only; `result` is null and saved history is not loaded | none |
| DELETE | `/duplicates/current` | none | `DuplicatesState` (202) | 409 `no-search` |
| GET | `/findings?category&minBytes&ignored=1` | none | `FindingsResponse` | 409 `never-scanned` |
| GET | `/report?format=json\|csv\|html\|text` | none | file | 400 `bad-format`, 409 `never-scanned` |
| POST | `/reveal` | `PathRequest` | 204 | 400 `outside-root`, 404 `not-found`, 409 `never-scanned` |
| POST | `/ask` | `AskRequest {path \| findingId, question}` | `AskResponse {answer}` (Markdown from the person's own `claude -p`, one turn, no tools; only metadata is sent) | 409 `ask-unavailable`/`never-scanned`, 400 `outside-root`, 404 `not-found` |
| POST | `/choose-folder` | `ChooseRequest {purpose: scan\|protect\|duplicates}` | `ChooseResponse {path}` (empty when cancelled; shows the macOS chooser on this Mac) | 400, 409 `sandboxed` |
| GET | `/history` | none | `HistoryResponse` | none |
| GET | `/history/diff?from&to` | none | `DiffResponse` (`from` is null while there is no earlier scan of the same folder; empty IDs mean the newest and the one before) | 404 `not-found`, 409 `never-scanned` |
| GET/POST | `/settings` | `Settings` (fields left out keep their value) | `Settings` | 400 |
| GET | `/daemon` | none | `Daemon` (installed, running or waiting for another ebb to close, what it did last, log path) | none |
| POST | `/daemon/install\|restart\|uninstall` | none | `Daemon` (202 when the server answering is the service itself; it acts right after) | 400, 409 `unsupported` |
| GET | `/presets` | none | `PresetView[]` | none |
| POST | `/plans` | `PlanRequest {findingIds?, paths?, preset?, app?, appPaths?, duplicates?, source?}` (`app`: name or bundle ID to uninstall; Apple's apps are refused) | `Plan` | 400, 409 `never-scanned`, `duplicates-changed` |
| GET | `/plans` | none | `PendingPlans {plans}` (made by an agent or the CLI, waiting for the person's approval, oldest first) | none |
| GET | `/plans/{id}` | none | `Plan` | 404 `no-plan` |
| POST | `/plans/{id}/approve` | none | `Plan` (approval only; whoever made the plan runs it) | 404 `no-plan` |
| POST | `/plans/{id}/execute` | none | `PlanResult` (events `plan.progress` per item, `plan.done`; `freed` is the estimate, `space {freeBefore, freeAfter, gained}` is the free space the volumes reported around the run) | 404, 409 `needs-approval`, 409 `scan-running`, 409 `cleaning`, 409 `searching`, 410 `plan-expired` |
| GET | `/ops?limit` | none | `OpsResponse` | none |
| POST | `/ops/{id}/undo` | none | 204 | 400 |
| GET/POST | `/notes` | `NoteRequest {key, text}` (empty text removes) | `{key: text}` | 400 |
| GET/POST | `/ignores` | `IgnoreRequest {findingId}` | `{findingId: time}` | none |
| DELETE | `/ignores/{id}` | none | `{findingId: time}` | none |
| POST | `/events/ticket` | none | `{ticket}` | 401 |
| GET | `/events?ticket` | none | `text/event-stream` | 401 |
| POST | `/pair` | `PairRequest {key}` | `PairResponse` | 400, 403 `origin-not-allowed`/`link-expired` |
| GET | `/web` | none | `WebAccess` | 401, 403 `local-only` |
| POST | `/web/allow` | `{origin}` | `WebAccess` | 400, 401, 403 `local-only` |
| POST | `/web/deny` | `{origin}` | `WebAccess` | 400, 401, 403 `local-only` |

`directory-list-v1` advertises the additive directory endpoint. `q` is a case-insensitive name substring applied across the complete folder before limiting results. `total` and `matched` count eligible entries; `truncated` means more matches exist. `unreadable` counts failed entry metadata; `changed` counts newly found folders, links or larger files needing a rescan. Stored children retain scan-time metadata; regular files below 1 MiB of allocated space are read live through root-confined descriptors. No file contents are read. `alloc` remains allocated bytes; `bytes` conservatively estimates reclaimable space, excluding known shared/hard-linked blocks. `/explain` also accepts these small files. The older `/children` contract stays compatible.

`cleanup-space-change-v1` advertises `space` on `PlanResult`. It is present only when the run deleted something for good (a delete, a tool command or emptying Trash) and every affected volume could be read before and after. `gained` is `freeAfter - freeBefore` in bytes, summed over those volumes. It can be zero or negative: other writers and local snapshots move free space too, and items moved to Trash never change it.

Plans expire after 10 minutes and run once. A plan needs approval unless every runnable item is `regenerable` and
`[mcp] auto_execute = "regenerable"` (the default). Execute re-checks every item: it must still be the same file
system object (device and inode) the plan saw, regular-file metadata must still match the review, it must pass the guard (protected locations, scanned root, your protect
list, case and symlink variants included) and its owner app must not be running. A permanent delete of a folder no known tool keeps (`action.unowned`, the catch-all cache and log rules) is refused when the folder holds a `.git` entry at any depth, cannot be read to rule that out, or a process of this user has a file open in it (one `lsof` reading per plan and per run; a reading that fails refuses nothing). `GET /findings?ignored=1` also
returns ignored findings, flagged.

An app inspection's review items and operation records may include `appContext`. A verified
background helper can carry `serviceLabel` and its recorded executable path in `program`.
`appReview.bundleId` carries the recorded application identifier independently of the selected items, including for data-only reviews.
The private inspection proof and the reviewed action still determine what can run.

Duplicate removal uses `duplicates: {resultTime, keepPaths}` with the exact saved search time and one copy to
keep per selected group. It cannot be combined with paths, findings, a preset or app removal. The engine derives
the extra copies from its own current result; every item needs approval and moves to Trash. Clients check the
`verified-duplicate-removal-v1` health capability and the result's `verification: "stable-files-v1"` marker.
Legacy results must be searched again; clients must not fall back to an ordinary path-only duplicate plan.

Verified results retain each group's full SHA-256 digest and each copy's file stamp (device, inode, size,
nanosecond modification/change times, mode and link count). Hashing rejects nonregular files, replacement leaf
symlinks, unexpected sizes and changed metadata across the read or between sample/full passes. Planning checks
the saved stamps; execution checks both the target and the kept copy again. A stale or missing search/copy at
planning returns 409 `duplicates-changed`; an execution-time change refuses that item without removing it.
These are metadata checks against a stable content read, not a filesystem snapshot or a lock against concurrent
writers. Ordinary path plans remain available for explicit file review; directory contents are not recursively frozen.

Routes that manage web access (`GET /web`, `POST /web/allow`, `POST /web/deny`) and the background service
(`/daemon/*` POSTs) accept only this machine's own token, never a token issued to a paired page.

A plan item is also blocked when the last scan does not vouch for it: a path it never saw, a mounted disk or a
folder holding one, anything inside a cloud-synced folder or ebb's own settings and history. A cleanup and a scan
never run at the same time. Only one cleanup runs at a time.

Paths are accepted in display form (`/Users/me/...`) or real form (`/System/Volumes/Data/Users/me/...`) and must lie
inside the scanned root.

## Events

`event: <name>` with JSON `data`: `hello`, `scan.progress` (`Progress`), `scan.done` (`Meta`), `findings.changed`,
`plan.progress`, `plan.done`, `history.changed`, `plans.changed` (a plan from an agent or the CLI waits for approval,
or no longer does), `duplicates.progress`, `duplicates.done`. A `: ping` comment is sent every 25 s.

## Pairing (hosted web app)

1. `GET /health` from the page tells "no server" apart from "server, origin not allowed" (`allowed`).
2. `ebb open` on the machine stores the hash of a one-time key for an allowed origin and opens
   `<origin>/#key=<key>&port=<port>`. The fragment never reaches a server. A key works once, for 5 minutes and only
   for the origin it was made for. Running the command is the consent: only someone at the machine can.
3. The page sends `POST /pair` `PairRequest {key}` with its `Origin` header and no token. It receives
   `PairResponse {token, device, version}`: a token issued to that origin (only its hash is stored). Unknown origin →
   403 `origin-not-allowed`; no key → 400; an unknown, used or expired key → 403 `link-expired`. An `Origin` header
   alone never releases a token: any local process can send one.
4. `GET /web`, `POST /web/allow {origin}`, `POST /web/deny {origin}` manage the list (`WebAccess`); deny also
   revokes every token issued to that origin.
