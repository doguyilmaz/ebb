# Duplicate drawing callback investigation

November 17, 2026. Accepted package remains **0.8.129 /375**, source `44f823a`. **The drawing defect remains open.** No diagnostic or clipping experiment was retained in production.

## Reproduction and fixture identity

A fresh isolated copy of 375 used six owned PNG/PDF fixtures (6,810,914 bytes). Broad results contained three groups; reference results contained one. Returning from reference to broad results omitted trailing copy controls and preview metadata while accessibility still exposed them. The result was reproduced in both the unchanged package and the instrumented copy.

The previously used `ebb-desktop-qa-5lgsg0af` bundle could not be acquired and was not running. Its current Info.plist reports **0.2.0 /189**, conflicting with the earlier restored-361 record. It was left unchanged; no cause for that discrepancy is established.

The native reference chooser did not produce an observable panel in two attempts. AppKit logged a panel-service request; this does not establish whether the cause belongs to the application or the inspection environment. Reference searches were therefore submitted to the isolated helper, whose PID, executable and port were checked, with its token held in memory. The ordinary native event/result pipeline updated the view. This verifies the drawing reproduction, **not native chooser acceptance**. No review, removal or restore was performed.

## New evidence

The scoped diagnostic records geometry, native draw callbacks, CGContext clip bounds and ancestor layer geometry, without file contents, tokens or file identifiers. During the incomplete narrow result at 09:57:35, it recorded all **14 expected instrumented draw callbacks**: four row buttons, two row-size fields and eight preview-caption fields. Control bounds were nonzero, controls were visible, and drawing clips included their bounds. Thus missing draw callbacks, zero-size controls and a clip excluding those controls do not explain that observation. This does not prove whether the remaining fault occurs in application composition, the compositor or capture.

Small controls inherited large drawing regions from their enclosing row/panel. Apple documents that modern AppKit views may draw beyond their bounds by default; this is not itself a defect. [Apple's AppKit explanation](https://developer.apple.com/videos/play/wwdc2023/10054) and [clipping contract](https://developer.apple.com/documentation/appkit/nsview/clipstobounds).

One controlled candidate explicitly clipped caption fields, row metadata fields and copy buttons to their own bounds. The diagnostic confirmed the smaller clips, and its first narrow capture was complete. **The next wide transition was incomplete again.** The candidate was rejected and fully reverted. A single complete capture is insufficient acceptance. Earlier backing/constraint experiments remain rejected too; do not repeat them as presumed fixes.

## Profiling limits and preservation

An earlier 70.61-second Animation Hitches recording completed, but the intended reference transition did not occur during it because the chooser remained pending. It reported zero potential-hang rows, 69 update rows and 464 hitch rows; these are not an accepted frame-rate measurement or an explanation for the later reproduced defect. Display-wide frame-lifetime rows lack process attribution. The completed trace was exported and removed; at removal its regular files totaled 126,804,959 logical bytes. Its larger in-progress size is not a cleanup-saving claim.

All six fixture hashes and 101 existing comparison bundles / 505 hashes matched. The untouched prepared 375 bundle remains available. The completed diagnostic Swift scratch directory was checked for open files and removed: 1,002 files / 278,425,600 unique allocated bytes. Allocated blocks do not measure physical APFS free-space recovery. Small diagnostic sources/logs remain under `/tmp/ebb-duplicate-paint-375-*`; rejected source is archived separately. The next investigation must use evidence beyond a missing-layout/draw hypothesis. Whole-app frame pacing and the seven parent workstreams remain open.

[Machine-readable observations](native-duplicate-paint-callbacks.json).

November 17 follow-up: the [minimal composition/occlusion control](native-duplicate-composition.md) reproduces omissions without the engine and records complete layer rendering while the observed window is inactive, non-key and occluded. This narrows what these captures establish; a measured foreground-visible transition is still required before diagnosing or closing a production paint defect. Native 380 reference chooser selection now passes for owned media.
