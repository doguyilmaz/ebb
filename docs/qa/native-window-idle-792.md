# Idle with the ebb workspace open, minimized and closed

The launch benchmark now measures all three window states on the same fresh desktop and helper processes. It opens a prepared build with an isolated bundle identifier and a generated 28-file saved scan. The menu bar setting is enabled explicitly. The probe requires an actual status-menu accessibility element in the minimized and closed states.

The probe uses the workspace's native minimize and close buttons. It checks the Accessibility and WindowServer state before and after each sample period. It restores the minimized window before closing it, then reopens the app through Launch Services and verifies that the saved dashboard and its map action are available. Both process start times must still match. After quit, the helper must exit and remove its server record. The fixture and saved scan fingerprints must remain byte-identical.

Each state settles for three seconds before sampling. The probe reads operating-system counters once per second and leaves the Accessibility tree alone during the timed interval. Open-descriptor observations count populated entries returned by the kernel. The report includes thread count, RSS, physical footprint, CPU time, interrupts, package-idle wakeups and physical disk I/O for each process. The runs below used Mac14,9 on macOS 26.7.1, AC power, with no thermal warning reported. Fresh processes used warm OS caches.

## Paired results

Three measured launches per build followed one warm-up. Values are medians across the three launches. CPU is cumulative process time over each 10-second window. Memory is the median sampled physical footprint, in MiB.

| Window state | 791 desktop CPU | 792 desktop CPU | 791 helper CPU | 792 helper CPU | 791 footprint desktop / helper | 792 footprint desktop / helper |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Open | 30.40 ms | 22.28 ms | 1.51 ms | 1.20 ms | 41.09 / 8.28 | 40.78 / 7.99 |
| Minimized | 9.79 ms | 7.06 ms | 2.39 ms | 1.09 ms | 41.36 / 8.38 | 41.05 / 8.02 |
| Closed | 3.72 ms | 3.76 ms | 0.90 ms | 0.93 ms | 38.09 / 8.38 | 37.91 / 8.06 |

After closing the workspace, both processes had five fewer descriptors in all six measured runs. The desktop went from 21 to 16 and the helper from 38 to 33. Each closed sample used fewer than 4.5 ms desktop CPU and 1.3 ms helper CPU. Neither process wrote to disk during the sampled intervals. The only observed read was 16 KiB in one open-window run on 791. Closed-window desktop interrupt counts were 4–5 for both builds. Reopening took 257–284 ms on 791 and 281–295 ms on 792. Each reopen preserved both process identities and every owned helper stopped after quit.

The inter-build open and closed CPU ranges overlap. The sample does not establish a speedup. The state order was fixed within each launch, and this is one small saved scan with one close/reopen per launch. Long-run leaks, larger inventories, frame pacing, and system-wide power or GPU attribution remain separate release checks.

The existing timing-only mode also passed a fresh empty launch and one warm-up on 792, with no saved scan created. The CLI rejects window-state sampling without a saved fixture and a positive idle interval.

[Raw samples](native-window-idle-792.json) · [Chart](../../dist/native/Comparisons/791-792/window-idle.html)

## Reproduce

Run from the checkout on an active macOS desktop with Accessibility permission. Three measured launches per build follow one warm-up. Starting order alternates.

```sh
rtk proxy python3 scripts/native-launch-benchmark.py 'dist/Compare Apps/05 Önce ve sonra/791-792/Önce · Native - 0.8.545 (791).app' \
  --against 'dist/Compare Apps/05 Önce ve sonra/791-792/Sonra · Native - 0.8.546 (792).app' \
  --scenario small --runs 3 --idle-seconds 10 --window-idle
```
