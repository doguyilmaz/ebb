# Cleanup review details focus

A pointer click on **Review 1 selected** in build **0.8.506 /752** opened the sheet with the first **Details** button focused. The focus target was safe and reachable. The default blue frame was visually inconsistent with ebb's other review controls. [First-use replay](native-first-use-live-752.md).

Build **0.8.507 /753** uses ebb's tide outline around that control when it has focus. The outline is an overlay that does not change row sizing or intercept clicks. The button retains its label, path hint and per-row keyboard focus binding. On macOS 14 and later the existing focus modifier suppresses the system effect. Earlier supported macOS versions keep the system focus effect.

An initial style experiment increased the two-association review's content to 194 points in its 188-point viewport. The existing layout regression caught the extra scroll. The final outline leaves the original row sizing in place. The rerun passed the two-item viewport assertion in both appearances and completed 154 XCTest cases with two conditional skips and no failures. All 58 Swift Testing cases passed.

Both locally signed builds opened the same review by pointer in a 1200 × 792-point light window. In a 64 × 32-pixel area around the control, the count of strongly blue pixels fell from 476 to zero. The focused Details control remained visible. In 753, Space opened the exact file's details, and Escape restored focus to the same row. The confirmation remained disabled without acknowledgement. Discard returned to the checked Browse entry with all four payloads and both saved scan files intact, zero operations and zero pending reviews.

The 753 app passed strict signature verification. The bundled helper passed the seven bound-source, duplicate and mixed-review checks. The foreground check used the current macOS host. Spoken VoiceOver and independent frame-timing checks remain open.

[752 and 753 review captures](../../dist/native/Comparisons/752-753/review-focus.html) · [Recorded checks](../../dist/native/Comparisons/752-753/checks.json)
