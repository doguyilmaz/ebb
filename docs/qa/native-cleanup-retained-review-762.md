# Keep the cleanup decision beside the checked items

Build **0.8.515 /761** kept the earlier list after a read failure. The summary still said **Available to review**, and **Try again** appeared beside the page total. A request held during an explicit reread could also leave the earlier inspector able to change the draft and submit a plan.

Build **0.8.516 /762** keeps the checked items and filters visible. The summary describes the earlier suggestions. **Read again** uses the selection footer and becomes **Reading items…** while the read is in progress. The draft can be inspected during a read or a busy operation. Selection changes and review preparation resume with the current findings. The recorded location picker and permanent-deletion warning retain their existing behavior.

## Verification

- Both new regression tests failed on 761. The mounted views reported previous suggestions as available and exposed selection controls during a busy operation. The held-response test observed a changed check and an attempted review request while the explicit reread was still pending.
- 48 focused XCTest cases and 49 Swift Testing cases passed on 762. The mounted checks cover the 1,112-point light workspace and the 1,340-point dark workspace with long names and one checked item outside the filter. The outline retained its frame and the checked IDs across failure, reread, busy and recovered states. The held-response test recorded only findings reads before the refreshed evidence arrived.
- The locally signed 762 bundle passed strict, deep signature verification. An isolated desktop replay used a loopback relay connected to the packaged helper. The relay returned one controlled HTTP 503 path and held the reread until the UI showed **Reading items…**. The draft, filter, hidden-item count and permanent-deletion warning stayed visible. After recovery the live review contained only the two checked directories. Its destructive confirmation was left untouched, and Discard restored the same filter and draft. The helper recorded zero file operations, and three fixture files plus both saved scan files retained their fingerprints after shutdown.
- All seven packaged-helper bound location, scan, review and duplicate smoke checks passed.
- Full Swift package verification covered 1,191 XCTest cases with zero failures and seven opt-in skips, and 362 Swift Testing cases across 65 suites with zero failures.

[761 and 762 comparison](../../dist/native/Comparisons/761-762/cleanup-read.html) · [Verification results](../../dist/native/Comparisons/761-762/verification.json).

Physical frame presentation, spoken VoiceOver and direct distribution remain separate checks.
