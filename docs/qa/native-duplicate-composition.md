# Duplicate composition and occlusion control

November 17, 2026. Product source remains `c91737c` / prepared **0.8.139 /385**. This investigation changes only nonshipping QA infrastructure. No rendering workaround or production behavior change was accepted.

## New reproduction

The isolated prepared 380 application reproduced missing trailing metadata/actions in reference and broad-result captures. Native window zoom did not prevent the next omission. Its native reference chooser now worked: selected the owned `DetailDisk/Originals/Detail study.png`, accepted the chooser, searched its copies, cleared the reference, selected 1 MB and searched all files. Both expected groups returned. No review/removal ran. This is new scoped chooser acceptance; the earlier 375 unavailable-panel observation remains historically accurate.

A separate, minimal application now links the **unchanged production `DuplicateComparisonWorkspace`** with three in-memory groups and three copies per group. Toggling reference/broad result changes the sidebar and result time without a service connection, scan, file read, image decode or preview request. The same missing trailing row/caption drawing occurs in CUA captures. This rules out requiring the engine, preview decoding or the full workspace shell to reproduce the observation.

## Distinct layer evidence

The fixture's explicit Record layer composition action records the existing layer tree and renders it with `CALayer.render(in:)`. It does not call `layoutSubtreeIfNeeded`, `displayIfNeeded`, set `needsDisplay`, install a layer or force a transaction. The status text changes only after export. The first diagnostic image needed a vertical-coordinate correction in the exporter; the retained second export applies the root layer's flipped-geometry convention.

The retained tree contains 274 layers, no attached masks and no animation keys. Its [layer-rendered image](native-duplicate-composition-layer.png) includes the row metadata, Keep/Finder controls, right preview caption and heading actions missing in the immediately preceding CUA observation. [Raw layer/window record](native-duplicate-composition-layers.json).

The installed QuartzCore `CALayer.h` says the method renders directly from the layer tree, and warns it does not implement the full Core Animation composition model. Therefore this export is an independent **layer-rendering diagnostic**, not a screenshot of the physical display or proof that the compositor presents every pixel. The record button is also a subsequent interaction: these are adjacent observations, not simultaneous captures. Do not claim that this alone proves a capture-system defect or fixes the product.

## Window-state evidence changes the next action

All three second-probe records report:

| Property | Observed value |
| --- | --- |
| `NSApplication.isActive` | false |
| `NSWindow.isKeyWindow` | false |
| `NSWindow.isVisible` | true |
| `NSWindow.occlusionState.contains(.visible)` | false |
| Window frame | x256,y126;1000×772 |
| Screen visible frame | x0,y76;1512×872 |

The window fits within the reported screen. The records cover initial launch, after an explicit fixture-only activate/make-key action plus the transition, and after opening the fixture from Finder. None established a non-occluded foreground control. The reported window state is stronger evidence than inferring activity from screenshot traffic-light colors or accessibility focus.

The ordinary macOS screenshot keyboard route did not yield an image. Preview acquisition returned `timeoutReached`; the optional `cua.computer.launch_app` method was unavailable. No independent on-screen capture was obtained. No OS setting, capture permission or user application was changed to force access.

**The gate stays open, but its claim is narrower:** incomplete captures are reproducible while the measured diagnostic window is occluded. The current evidence does not establish the same defect in a foreground, non-occluded window. The next valid rendering acceptance run must record that state alongside the transition. Do not add repaint timers, layer resets, identity changes or another clipping/layout workaround on this evidence. Earlier layout, layer-backing and clipping experiments remain rejected.

## Reproducible harness

Sources: `macos/InteractionFixtures/Duplicates`. The shared builder is now `scripts/qa/build-native-interaction.py`; its Homebrew default and original bundle identifier remain compatible. Both fixtures compile in Swift 6 mode with strict signature verification. SwiftPM production targets do not include either fixture directory.

```sh
rtk proxy env DEVELOPER_DIR=/Applications/Xcode-26.6.0.app/Contents/Developer /usr/bin/xcrun swift build --package-path macos --scratch-path /private/tmp/ebb-duplicate-composition-build --jobs 1 --product EbbDesktop
rtk proxy env DEVELOPER_DIR=/Applications/Xcode-26.6.0.app/Contents/Developer python3 scripts/qa/build-native-interaction.py --fixture Duplicates --scratch-path /private/tmp/ebb-duplicate-composition-build --output '/private/tmp/ebb-duplicate-composition-qa/ebb Duplicate Window QA.app'
```

Choose a new output path when repeating. Use the actual production comparison controls; the top controls and export exist only in the fixture. No package version was bumped because product source did not change. The full debug product build and two diagnostic links passed. Existing production suites were not rerun for an unchanged implementation; this is not a new unit-test count or a physical frame-time measurement.

The final diagnostic app and tiny export records remain available. Both diagnostic apps and the isolated 380 application were closed through native UI; the clipboard viewer was closed and Finder navigation was restored. The normal ebb Preview remained untouched. All seven workstreams and full rendering/performance acceptance remain open.

## Preservation and cleanup

[Structured record](native-duplicate-composition.json) retains the three observed window states and final harness hashes. All **112 comparison apps /560 files** remained byte-identical. The inactive debug scratch, superseded first diagnostic app and builder-check app were removed after process/open-file checks: **581,177,344 allocated bytes /7,360 files**. The final fixture stays at `/private/tmp/ebb-duplicate-composition-qa/ebb Duplicate Window QA.app`; small layer exports remain alongside this document and in the owned temporary export directory.
