# Duplicate copy details and direct keeper choice

Source `36dd143`; prepared candidate **0.8.85 /331** is available at `dist/native-refined/Prepared/0.8.85-331/ebb Refined.app`.

## Observations and scope

Live build330 inspection showed the right-hand copy's size/date/location presentation partly clipped after selecting an image match. The simple isolated-panel and full-page selection fixtures both passed before implementation, so those baseline tests do **not** reproduce or establish the cause of that transient paint issue. It remains distinct from the deterministic selection bug below.

The full-page transition fixture exposed a separate reproducible mismatch: the detail changed to a different matching file while the native list still highlighted the first row. Four appearance/width cases failed the explicit selected-row assertion. `DuplicateMatchList` now observes `DuplicateChoices`; the coordinator retains its existing guards against unnecessary row reloads and updates the actual selection.

## Change

- Copy captions use four bounded native text fields with shared rows for name/allocated size and location/modified date. The width calculation reserves complete size/date strings before giving the remaining width to names and paths. Exact full paths remain in tooltips/accessibility and Finder/review actions. Locations inside the recorded result root omit only that shared root; sibling prefixes are not shortened.
- The compared preview has a nearby **Keep this** action. It pins the selected match and uses the same guarded choice operation as the native copies list. The list, Groups mode, PDF navigation, manual preview loading and final verified-removal review remain available.
- Changing a keeper only changes the proposed retained file. It performs no file operation and does not bypass final review, stamp validation or result ownership.

## Verification

Final focused run: 41 XCTest functions passed, zero failures, 14.112 seconds. Includes comparison layouts, PDF pagination/cache, reference search, filters, outline interaction, verified-plan serialization and three new metadata/choice checks. Four metadata transition renders cover both appearances and minimum/larger widths. Size/date labels are recognized within each preview region; native field bounds, inter-column gap, full-path retention and selected-row correspondence are checked separately.

The first native caption implementation truncated the size/date because a truncating text field's intrinsic width reflected its prior constrained frame. The new OCR checks caught eight failures. Measuring the complete string with the actual font and cell padding corrected this; assertions were retained.

The deterministic list-selection reproduction failed four assertions before its observation fix; the same checks pass after it. A 2,000-group debug projection check retained one projection build for 1,000 cached accesses (1.226 ms total); this is a cache-bound check, not a release/FPS or physical-input measurement.

Release packaging and strict/deep signature verification passed. Rechecked SHA-256 fingerprints preserve all 344 prior distribution files and all seven authored QA fixture/installer files. The 331 desktop hash is `7662e302987baf447f46b6100fe4c790d0ef91d85a34a6e2dc52f36d0ca406b8`; helper hash is `6efc83b6c0e43d40b31f4fdb71ff23df05ffbf076c0dc4cc9da79f79cd8ef97b`.

**Live verification remains pending.** The isolated QA copy was updated while closed, preserving its identity/environment. It subsequently launched, but CUA returned `cgWindowNotFound`; the continuation also failed for Finder. The agent has not observed the final live keeper/preview/review journey or a successful QA quit. Build330 remains the most recent live-verified candidate.

The user-requested cleanup removed 999,723,008 allocated bytes from the completed 331 Swift scratch, reinstallable web dependencies and generated web assets. It verified all 2,632 retained workspace files unchanged. Prepared apps, QA fixtures, test logs and renders were kept. No claim is made that the earlier whole-pane/first-frame paint concern is resolved solely by these tests. The global premium design, duplicate similarity/unscanned-scope expansion, reference parity, cloud/external safety and physical performance/leak goals remain open.
