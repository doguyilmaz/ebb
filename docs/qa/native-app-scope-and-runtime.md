# App inventory scope and native runtime paths

Date: 2026-11-14. Candidate `0.6.1` / `219`.

## Reproduced defects

- **[P2] Use the engine's configured state directory.** The native launcher forwarded `XDG_STATE_HOME` to the Go helper but looked for `server.json` and `ui-token` under the default home location. A new test failed all three path assertions before the fix. Native resolution now follows `internal/sys.StateDir`; an empty override keeps the default, and an `EBB_HOME` sandbox still ignores XDG paths. All six runtime path tests pass.
- **[P2] Keep related-file suggestions inside the scan.** When only Applications was scanned, small Preferences and LaunchAgents files outside that tree still appeared in an app's related-file list. An unseen large file could also be mistaken for an aggregated small file. Both regression fixtures failed before the fix. Library enumeration now skips unscanned/denied/mounted folders; a fallback file requires a scanned readable parent and less than 1 MiB allocated, matching the planner's existing rule. The planner already refused out-of-scan targets; this corrects what the UI offers, rather than claiming an execution bypass.

## Discovery improvement

The inventory now recognizes apps in the chosen scan folder, including an individual `.app` scan, plus standard app locations, Desktop and Downloads when those locations are present in the tree. Each folder includes one vendor-folder level. Discovery uses the published tree, deduplicates overlapping roots, accepts extension case differences, and stops at app bundles so embedded helpers do not become separate uninstall targets. It does not recursively search arbitrary unscanned disk locations.

Fixtures cover a portable app with an embedded helper, a vendor app, an individual bundle scan, duplicate discovery roots and out-of-scan Library data. Release Swift suite: **87 passed**. Full Go test suite, `go vet ./...`, and final app/cleanup/detection race checks passed. The candidate passed strict deep signature verification. No installed service or real application data was changed.

## Presentation

| Before | After | Why |
| --- | --- | --- |
| Choosing an app outside Applications could lead to an unhelpful scan instruction | Guidance asks to scan its containing folder | The folder inventory now supports that path |
| App-only scans offered Library files that review later refused | Only scan-backed related files are presented | Selection and final review agree about scope |
| Selected-folder and individual-bundle scans could show no apps | Known apps in those scan roots appear | Targeted review works without requiring a whole-Mac scan |

These checks establish specific correctness and scope behavior, not a complete security review or a claim that Spotlight discovers every installed app.
