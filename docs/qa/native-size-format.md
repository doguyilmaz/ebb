# Full-range native disk sizes

November 17, 2026. Focused correctness follow-up in parent workstream 7; all seven parent workstreams remain open.

## Reproduced defect and change

`DiskFormat.bytes`, `byteNumber` and `byteUnit` previously converted unsigned byte counts through `Int64(clamping:)`. Counts above the signed boundary displayed the same approximately 9.22 EB value. The new regression test failed four assertions before the fix; the local Turkish locale rendered both Int64.max and UInt64.max as `9,22 EB`. This was reproduced with synthetic extreme values, not an observed physical disk size.

Ordinary and signed counts retain Foundation's existing decimal byte formatting. Values outside the signed range are scaled to decimal exabytes and rounded to at most two fractional digits using localized numeric formatting, retaining Foundation's localized exabyte unit. UInt64.max now represents approximately 18.45 EB. Count/unit readouts share the same scaling, and no file sizes or removal calculations are changed.

The History chart also converted floating-point axis ticks directly to Int64. Its 15% upper-axis headroom can exceed both signed and unsigned boundaries. A checked axis formatter now handles finite ticks without a trapping integer conversion and displays unavailable nonfinite ticks as an em dash. Tests cover Double's rounded signed/unsigned boundaries, headroom, ordinary fractional ticks and nonfinite inputs, and draw the actual chart with UInt64.max data in both appearances.

## Verification

Before-fix regression: `/tmp/ebb-size-format-366-before.log` (two functions; four expected assertion failures). Final focused verification: **12 functions passed, no skips/failures** (11 XCTest + one Swift Testing), including existing Apps presentation, file-detail sizing, and 26 light/dark History layout states. The first post-fix run exposed a test-parser mistake: NumberFormatter refuses the attached unit; the test now parses the numeric portion while separately checking the exact unit suffix. No production assertion or tolerance was relaxed. Final log: `/tmp/ebb-size-format-366-final.log`. Source commit: `fad8900`. The change does not establish whole-app performance, leak freedom or full safety. System Activity uses a separate memory/rate formatter and is outside this disk-size change.

## Prepared package and preservation

Prepared **0.8.120 /366**, source `fad8900`, at `dist/native-refined/Prepared/0.8.120-366/ebb Refined.app`. Release packaging and strict deep signature verification passed. The normal installed target and running QA361 app were left unchanged; no live366 journey is claimed. The actual extreme-value chart was exercised in native component hosts. [Exact package hashes and verification record](native-size-format.json).

All **92 previous comparison bundles /460 recorded files**, six preview files and four Apps association fixture files remained unchanged before and after cleanup. After the owned build terminated and owner, identity and open-file checks passed, the unused scratch and Go-cache directories were removed: **1,374,093,312 allocated bytes /12,826 files**. The new package, earlier comparisons, test logs and QA fixtures remain. All seven parent workstreams are still open.
