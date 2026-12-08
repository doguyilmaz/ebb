# Browse search and view controls

Prepared **0.8.167 /413** from `040a383`.

In the 412 light render, the Browse search well and the gaps around the selected view both painted pure white with no active editor. The same points now match a tinted surface in each appearance. The focus outline is a thin blue stroke inside the search frame, and the view picker keeps keyboard focus distinct from selection. The first iteration let the filter fill the 36-point toolbar. The final control reserves the original 24-point height.

The search field keeps the native editor, magnifier, clear action and accessible name. The AppKit regression checks actual responder handoff, typed text reaching the filter binding, painted focus, clear and unchanged bounds. The first saved-folder regression measures the painted Contents title edges through the held read. Both appearances were inspected with authored file rows. [Light](images/browse413-controls-light.png) · [Dark](images/browse413-controls-dark.png).

The final Swift run passed 1,039 tests with seven optional skips. The app passed strict signature verification, and all 695 recorded file hashes across 139 earlier app bundles match. Removing the idle, ownership-checked scratch directory released 1,368,809,472 allocated bytes.
