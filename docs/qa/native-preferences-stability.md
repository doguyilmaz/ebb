# Preference save-state geometry

November 16, 2026. Source `e7cedda`. The persistent scope index is [NATIVE-REMAINING.md](../NATIVE-REMAINING.md); this is one layout correction within the larger redesign.

## Reproduction and change

The same mounted Settings view changed from an edited draft to saving, failure, retry and edited draft again. Before the fix, the Discard label moved about 55 points right while saving; the explanatory text moved about 30 points. Error details also changed the available width at 720-point content width.

The footer now reserves progress/detail slots, keeps the Save preferences label and action sizes stable, and gives its two-line explanation a consistent height and leading alignment. Progress still exists only while saving, error details only when an error exists, and the existing save/disable/discard behavior is unchanged. No transition or artificial delay was added.

## Verification

- Same-host geometry tested in light/dark at 720 and 1112 points, across saving/error/retry/edited states. Existing separate-state renders cover saved and offline too.
- All four Settings categories passed readable-control, no-default-outer-scroll and equal-panel-boundary checks in both appearances/sizes. Draft, navigation and save behavior tests passed.
- Eleven related functions passed across the validation runs. The final focused run passed all four feedback/duplicate-refresh tests after adjusting the measuring helper for disabled labels; seven other Settings behavior/layout functions had passed in the preceding run.
- OCR only locates the labels: horizontal position uses painted pixels, including low-contrast disabled text. Vertical location uses the cropped word boxes with the existing two-point OCR allowance. A broad pixel search above the subtitle could accidentally find the preceding title, so it is not used to claim vertical movement. Existing pixel-helper callers keep their original contrast threshold.
- Inspected the mounted narrow error and wide dark saving renders. These checks establish this footer's state behavior, not full-app smoothness, accessibility certification or design acceptance.

## Delivery

Prepared **0.8.90 /336** and its isolated sandbox QA copy passed strict deep signature verification. Earlier 62 app bundles are byte-identical; the normal installed app and existing Preview process were untouched.

Live QA: Settings showed engine 0.8.90. Changed the fixture low-space reminder from 10 to 11, saved and observed Preferences saved. Restored 10, saved again and observed the restored value and saved status. Settled footer positions remained consistent. Saving completed too quickly for a useful intermediate live capture; the controlled mounted regression covers that phase and error/retry. No removal or system-service control was performed. QA remains open on 336.

Removed the completed scratch build after checking it had no open files: **893,124,608 allocated bytes**. All 2,291 tracked/evidence files and all 63 retained bundles were unchanged by cleanup. Logs and the small verification renders remain as evidence.
