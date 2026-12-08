# APFS data-volume paths and change delivery

FSEvents reports a private delivery marker through the visible path of a firmlinked directory. The helper previously compared that event with the physical path used to create the marker. The mismatch waited for the delivery deadline and then ran a full scan. With a visible marker directory, a physical spelling of the selected root already worked. [Earlier measurements and reproduction](native-scan-workload-659.md#test-verification).

The helper now uses the visible spelling for the subscription and exact marker match after checking that both paths identify the same directory. File creation and removal still use the original private directory. Rescan authorization still requires positive delivery and change-history catch-up. A timeout continues to fall back to a full scan. [Apple FSEvents guide](https://developer.apple.com/library/archive/documentation/Darwin/Conceptual/FSEvents_ProgGuide/UsingtheFSEventsFramework/UsingtheFSEventsFramework.html).

The native regression covers a physical marker path, a physical scan root, and both together. It requires delivery of a real source change before acknowledgment and checks that the private markers stay out of the consumer's events. On the previous code, the two physical-marker cases hit the three-second test deadline while the physical-root-only case passed. All three cases passed three consecutive runs with the fix. The existing read-only source, cancelled-marker cleanup and deadline checks also passed.

## Signed helper comparison

Builds 659 and 660 opened the same generated 24,000-folder APFS tree on a Mac14,9 running macOS 26.7.1. Each case used four alternating request pairs following one warmup. Timings include the local API request and polling for the new saved result. Each pair preserved the selected root identity, reported the exact edited file allocation and produced matching saved counts and file entries. The content digest of the edited file also matched.

| Helper state directory | 659 median (range) | 660 median (range) |
| --- | ---: | ---: |
| Physical data-volume path | 5,468 ms (5,435–5,505) | 79 ms (52–148) |
| Visible path | 77 ms (62–135) | 75 ms (42–137) |

With the physical path, 659 did a full scan after the deadline on every measured request. Build 660 used the incremental path and relisted one folder. Both builds relisted one folder in the visible-path control, where the ranges overlap. This comparison concerns an edited selected folder on local APFS. [Raw samples](native-fsevents-fence-660.json).

Reproduce with `python3 scripts/native-bound-refresh-benchmark.py BASELINE_HELPER CANDIDATE_HELPER OUTPUT --physical-helper-home --repetitions 4`. To run the visible-path control, use `--both-incremental` in place of `--physical-helper-home`.

All 30 Go test packages passed. The app and FSEvents packages also passed under the Go race detector. Both prepared builds passed strict signature verification. The 660 packaged smoke test passed all five checks, including refusal of a replaced source and recovery by explicit reselection.
