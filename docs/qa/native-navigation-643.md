# Visible Storage and Browse navigation

The launch benchmark has an optional round trip through Storage and Browse for saved scans. It opens a separate copy of the prepared app, generates the scan with the packaged helper and keeps the package and recorded data intact. The app and helper use the isolated Demo home and a local port. For navigation, Launch Services opens the copy as a foreground app. The probe can raise its window through Accessibility before a transition.

```sh
python3 scripts/native-launch-benchmark.py dist/native/Prepared/0.8.397-643/ebb.app \
  --scenario small --scenario wide --runs 5 --navigation-cycles 2
```

The probe invokes the real sidebar buttons through Accessibility and checks the selected button and destination content after each press. ScreenCaptureKit captures the owned window. A sampled signature of its interior leaves out the sidebar, titlebar and window edges. The probe requires at least 200 ms of unchanged sampled content before dispatch. It records the time to the first changed frame, the intervals between further changed frames, the last change inside the capture interval, and the Accessibility action round trip. The frame clock is WindowServer's display timestamp. There are no retained screenshots or recordings. [Apple ScreenCaptureKit frame timestamps](https://developer.apple.com/documentation/screencapturekit/scstreamframeinfo/displaytime).

The report also records logical window bounds and whether the app was frontmost at both ends of each transition. That control matters because other foreground apps can change capture cadence. Frame intervals between content changes do not establish missed display deadlines. The fixed viewport and default Rings mode cover sidebar navigation. Physical pointer and trackpad latency, scroll, chart hover and drill-in, resize, Instruments hitch attribution and sustained resources each need their own probes.

## Prepared 0.8.397 build 643

The Apple Silicon Mac14,9 ran macOS 26.7.1 with a 60 Hz display and Reduce Motion disabled. Five launches followed one warmup for each dataset. Each measured launch completed two Storage → Browse → Storage round trips. All 40 transitions verified the destination, began and ended with ebb frontmost, and retained the same 1380 × 900 logical window. The two fixtures had 28 and 16,800 files respectively. Their generated inputs and saved scans matched their fingerprints after the run. Every helper exited and removed its server record after quit.

| Destination | 28 files, first changed frame | 16,800 files, first changed frame |
| --- | ---: | ---: |
| Browse, first entry | 223.8 ms (221.7–228.8) | 231.9 ms (225.1–237.3) |
| Browse, return | 179.3 ms (169.3–197.0) | 177.3 ms (171.6–202.5) |
| Storage, first return | 108.2 ms (79.9–121.6) | 99.3 ms (91.8–116.3) |
| Storage, second return | 103.5 ms (79.7–115.2) | 88.0 ms (84.0–116.9) |

Each cell shows the median and range of five Accessibility presses. For first entry to Browse, the Accessibility press itself took a median 160.6 ms on the small fixture and 162.5 ms on the wide one. The measured input includes Accessibility IPC, action handling and observation. It cannot be attributed to the app's main thread from this capture.

First entry to wide Browse produced multiple visibly changed samples in all five measured launches. The last change fell at a median 506.7 ms from dispatch (474.5–517.1). The 65 intervals had a median of 16.6 ms and a range of 14.5–88.6 ms. Every other measured transition yielded one sampled interior change. Instrumentation inside the app and Instruments are needed to distinguish chart presentation, late data and missed frames. An earlier mixed-focus pilot had different cadence and is excluded from this baseline. [Raw navigation observations](native-navigation-643.json).

## Tool verification

The two Swift probe files type-check in Swift 6 with warnings treated as errors. The existing launch and idle modes still run on both empty and saved fixtures. Each control run returned both desktop and helper samples and verified engine shutdown. The prepared app passed strict signature validation after the tests. The 1.58 MiB of remaining owned scratch was removed after the probe and helper processes exited.
