# Workspace search and Browse compatibility

Prepared **0.8.169 /415** from `6732435` and `60966a2`.

The idle search well painted pure white in light-mode Apps, Homebrew and Clean up on 414. The mounted workspace tests now find the same tinted surface in both appearances and the same 24-point control height. Browse retains its matching view picker and search well. The native editor keeps its magnifier, label, typed input and clear button. Keyboard focus draws a thin blue outline inside the field. [Light Homebrew fixture](images/search415-homebrew-light.png) · [Dark Homebrew fixture](images/search415-homebrew-dark.png).

Without `directory-list-v1`, the previous chart fetched an unused list and waited for it. The first List could have its scanned rows ready while the chart still blocked selection. Both reproductions fail on 414 and pass on 415. The chart owns `/tree`, and each List owns either `/directory` or `/children`. The older List keeps local name filtering and a bounded cache. The live List retains disabled rows during a filter refresh in the same folder and hides them if the request fails. The panel and native table stay in place through failure and recovery.

Directory replies must match the requested folder. The view also checks the scan, connection, refresh and filter before enabling rows. The older engine path was exercised with a capability fixture. The packaged helper is the current engine.

The packaged helper returned a tree, a scanned listing and a filtered live listing from an owned folder with a literal plus and accented characters. All three endpoints rejected a wrong token and a path outside the selected scan. The three fixture hashes still matched.

The final isolated Swift run passed 1,047 tests with seven opt-in skips. Two Settings layout tests failed during the first full run alongside release packaging. Both passed alone and in the full rerun. All 34 Go packages passed. Strict app signature verification passed, and all 705 hashes match across the 141 earlier bundles. Removing the idle scratch folder released 1,377,046,528 allocated bytes.
