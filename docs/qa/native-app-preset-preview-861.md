# Preview the files selected for app removal

In **0.8.615 (861)**, choosing a preset in Apps previews the change to the entire draft, including checked files outside the current filter. Each option shows the number of locations and their measured size. The footer shows the number of additions and removals. **Use selection** updates the draft. **Cancel** and Escape keep the previous checkmarks. The existing review still lists the exact paths and requires its own approval before files can move.

In 860, clicking a preset immediately replaced the draft. For example, switching from recent-document history to the app and routine data silently unchecked the history file. In 861 the same fixture shows **Add 3 · Uncheck 1** before that change. Opening a preview creates no pending review.

### Saved scans

The disk scanner can associate a direct child of Library/Application Support, Library/Caches or Library/Logs with an app by its display or bundle filename. The saved size inventory does not record the discovery rule. A matching name alone now requires individual selection on this screen. The group checkbox, presets and Reset app shortcut use the same narrowed set. An explicit individual choice survives a refresh while it remains eligible. The file inspector explains the match.

The saved fixture contains Archive Studio.app, its identifier-named cache and preferences, and a same-name Application Support folder. The signed helper returned all three related locations. In the native disk-scan workspace, **App and routine data** produced an unapproved review containing the bundle, cache and preferences. The same-name folder stayed on disk and outside the plan. Discarding the review preserved every test file.

### Verification

The affected Swift suites passed 72 tests, covering selection membership, refresh, both appearances, review presentation and detail geometry. The selected tests took 48 seconds. Preparing the comparison package took 164 seconds, including 150 seconds for the release Swift build. The app and helper passed strict local signature verification on macOS 26.7.1.

All 30 Go packages with tests passed. The packaged-helper checks exercised bound scanning and replacement refusal, protected data shared by multiple installations, exact Trash and restore, and service review in Demo. They operated on generated fixtures.

On the packaged app at a 1200 × 792 window, the preview stayed inside the owner window. Escape retained the checked history file. Applying routine data produced precisely the app, cache and preferences in the review. Cancelling Deselect all retained those same three locations. Explicitly applying Deselect all emptied the draft. All reviews were discarded. The fixture fingerprints, including a separate document and the name-matched support folder, were unchanged. An earlier foreground run lost the popover before the first choice was read. The isolated repeat completed. Physical keyboard input and spoken VoiceOver remain unverified here.

[Live window](../../dist/native/Comparisons/860-861/live-preview.png) · [Live review paths](../../dist/native/Comparisons/860-861/live-review.txt) · [Saved review paths](../../dist/native/Comparisons/860-861/saved-review.txt)

### Scan and recovery measurements

On the same warm local APFS workload, each version ran one warm-up and three measured passes across 55,032 files and 279 directories. The helpers returned matching tree fingerprints and 16 exact duplicate groups. Every run checked that only the selected copies entered the fixture Trash, then restored the copies and verified their bytes.

| Median per run | 860 | 861 |
| --- | ---: | ---: |
| Full scan, wall time | 103 ms | 88 ms |
| Full scan, process CPU time | 170 ms | 160 ms |
| Full scan, peak resident memory | 27.8 MiB | 28.0 MiB |
| Refresh with unchanged file contents | 179 ms | 294 ms |
| Exact duplicate search | 15.4 ms | 15.9 ms |

The three 861 refresh times were 74, 294 and 580 ms. A separate five-pair run started 861 first after the other QA jobs exited. The median unchanged refresh was 191 ms on 860 and 187 ms on 861. [Reversed-order samples](../../dist/native/Comparisons/860-861/workload-reverse.json). This run does not isolate the source of that variation. The measurement covers the helper on generated files with warm filesystem caches. These numbers do not establish throughput on a user's drive or physical UI frame pacing.

[Raw paired workload](../../dist/native/Comparisons/860-861/workload.json) · [App inspection, review and recovery checks](../../dist/native/Comparisons/860-861/inspection.json) · [App presence checks](../../dist/native/Comparisons/860-861/presence.json)

### Desktop launch and idle

Three fresh desktop/helper launches reopened a 28-file saved scan after one warm-up. On this Mac with warm filesystem caches the first window appeared at a median of 262 ms. The workspace was available through Accessibility at 581 ms. During five seconds of idle time the desktop consumed 1.81 ms of CPU with a median physical footprint of 41.8 MiB. The sampled helper CPU delta rounded to 0.00 ms with a footprint of 8.1 MiB. The benchmark verified source fingerprints and helper exit after each quit. Long-session memory growth needs a separate test. [Process counters and launch samples](../../dist/native/Comparisons/860-861/idle.json)

Three additional native integration tests used the packaged helper for ranked photos, ordered PDF page comparison and the large image catalog. They checked guarded previews, stale or cancelled results, and that scoped comparison did not start a disk-wide scan. [Photos](../../dist/native/Comparisons/860-861/similar-photos.json) · [PDFs](../../dist/native/Comparisons/860-861/similar-pdfs.json) · [Image catalog](../../dist/native/Comparisons/860-861/image-catalog.json)

### Full desktop audit

The full XCTest run executed 1,278 cases with eight opt-in cases skipped and zero failures. In the separate Swift Testing runner, three event-burst fixtures timed out during connection while the package was running concurrently with other checks. All 384 tests in 65 suites passed in an isolated serial run (62.4 s). The mocked connection timeout remains sensitive to test-runner load.

Screenshots from the first run showed intact labels that Vision had omitted or merged with adjacent icons. The affected checks now retry missing labels on resampled copies of the same captured frame. Alignment checks use the actual painted pixels. Visibility and geometry assertions remain in place. The packaged helper and opt-in checks for this audit are recorded with [build 862](native-restore-history-862.md).
