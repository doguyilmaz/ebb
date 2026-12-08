# Keep the Storage dashboard on one scan during replacement, build 637

| Before | After | Why |
| --- | --- | --- |
| During the transition, the heading could still refer to the earlier scan while independently loaded sections began showing the replacement. | Storage keeps the earlier map, ages, capacity and cleanup estimate together during the brief handoff. | Every value on screen describes the scan named in the heading. |
| A native map callback could already be queued when its scan was replaced. | The links and map actions check their originating scan and helper. The saved view shows that the new scan is opening. | The user can see when actions are available, and a retired item cannot route into the new scan. |

The handoff preserves the map's position and existing workspace dimensions. The existing time limit allows the new scan to appear even when one of its summaries is slow.

The old reading is captured before live events reset the read phases. The waiting label shares the map footer's existing space. The brief opacity transition applies to the first dashboard reveal. Updates within the dashboard keep the existing panel and change its values immediately. The exploration hint appears when the current map has items to select.

## Verification

- The same-location fixture invalidates the earlier result before the replacement status arrives. The replacement map and capacity then arrive while the age read is held. The heading and rendered map and age labels stay with the earlier result. Both a queued folder open and a queued file inspection from the earlier map are refused. Releasing the age read updates the displayed scan and restores interaction in the same native map view and frame.
- A same-scan invalidation exercises the read deadline independently. The temporary reading is released, the pane shows the pending map and the window fits without an outer scroller.
- An earlier full run sampled the outgoing Storage chart during the transition to Browse. The handoff test now identifies the Browse chart and waits for its exact tree. It still checks that the same Browse view and frame survive the detailed read.
- All 65 focused checks passed across Storage, Browse, chart interaction, scan completion events and saved locations. The layout checks include light and dark appearances at minimum and default workspace sizes.
- The final full Swift run passed 1,066 XCTest cases and 325 Swift Testing cases, with 7 XCTest skips.
- Build 637 passes strict app signature verification and all five packaged bound-scan checks. These exercise selection, rescan, detached-source recovery, rejection of a replacement at the same path and recovery after fresh selection. Build 636's app executable, helper and bundle metadata match their checksums.
- The transition checks use a mounted AppKit fixture and held reads. Foreground pointer and VoiceOver interaction and compositor frame timing remain open.
