# Browse list refresh and exact row inspection

The table verified equality with each fresh list but retained the earlier array. After an equivalent response, the next view update compared every row again. Build 914 verifies the incoming values, including the UTF-8 spelling of names and paths, and hands the verified array to the displayed and cached row order. A changed protection flag or filename spelling still causes a reload. The entire inventory stays available to filtered name sorts.

The detail action now carries the selected file record from AppKit. Previously, Browse searched the visible inventory by Swift string equality, which can match another filename. The fixture contains a local PDF with a composed accent and an online-only PDF with a decomposed accent. Both names render as café.pdf. The live-list Return key and the saved-list context menu open the second file with its own path bytes and availability evidence.

## Reproduction and checks

On the previous implementation, both buffer identity checks failed. Opening Details also picked the wrong PDF in the two workspace modes and issued one live explanation request. On build 914 the selected path matched byte-for-byte, the panel showed “Online only”, and the transport recorded zero explanation requests. The fixture supplied scan records to the real workspace. It did not mount a cloud provider or read a user's PDFs.

53 focused release XCTest cases passed, spanning table interactions, large lists, path detail, filtering, local size presentation, directory loading and hidden selections. The control builds used the same new regression tests.

## Measurements

On a Mac14,9 running macOS 26.7.1, each microbenchmark process displayed the original 2,000 files, received an equivalent JSON-decoded array, then timed 120 updates against that array. The initial equivalence check and decoding are outside the timer. Five release XCTest processes per version ran in alternating order. The navigation benchmark used fresh signed processes, warm OS caches, one warm-up and three measured launches per version, each with three Storage → Browse → Storage cycles. Compilation overlapped part of that run.

| Median | 913 | 914 |
| --- | ---: | ---: |
| 120 table updates after equivalent refresh (ms) | 58.09 | 0.04 |
| First Browse entry to first visible change (ms) | 131.70 | 123.91 |
| Return to Browse to first visible change (ms) | 112.19 | 112.45 |
| First Browse entry to last observed change (ms) | 185.53 | 186.29 |
| Desktop CPU over three round trips (ms) | 972.37 | 948.15 |
| Desktop physical footprint (MiB) | 59.33 | 59.99 |

All nine wheel inputs per version moved the table. The later visits restored the list position and the window frame stayed fixed. Both source fingerprints survived, and the helper exited after each quit. The speedup applies to repeated table updates after an equivalent response. The first navigation still takes about 186 ms to settle. These short samples do not establish a whole-app navigation improvement or measure long-run leaks. Multi-selection and cleanup ownership for canonically equivalent paths require separate verification.

[Table measurements](../../dist/native/Comparisons/913-914/micro.json) · [Navigation and resource samples](../../dist/native/Comparisons/913-914/paired.json) · [Comparison chart](../../dist/native/Comparisons/913-914/compare.html)
