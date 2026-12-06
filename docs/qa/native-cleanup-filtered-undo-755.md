# Keep actions without Undo visible before confirmation

Build **0.8.508 /754** counted hidden cleanup tools in the review footer but only withheld confirmation for hidden permanent deletions. In a 13-action review with twelve moves to Trash and one cleanup tool, searching for the twelve moves left **Run 13 actions** enabled after acknowledgement. The review still covered the whole plan.

Build **0.8.509 /755** uses the same action groups for the footer and the confirmation check. When a search hides any action that ebb cannot undo, the footer names the hidden scope, offers **Show all to continue**, and disables confirmation. This covers permanent deletions, emptying Trash, cleanup tools, and other runnable action types. Hidden moves to Trash continue to appear in the scope count. Kept and manual entries do not affect the confirmation rule.

The check uses the existing counts for four action groups. It does no extra search over the plan, sends the original plan when confirmed, and applies to both execution and approval for another client.

## Verification

- The new mounted light and dark fixture reproduced the missing warning and recovery action on the earlier code. It uses a long accented file name, a protected CJK file name, thirteen runnable actions, and a search that alternates between the Trash rows and the tool. The updated check verifies the warning and action fit on the same footer row. All **43 focused XCTest cases** passed.
- Both prepared bundles verified with strict codesign and opened an owned, bound scan in a fresh sandbox. After acknowledgement, the foreground run verified that search left confirmation enabled in 754 and disabled it in 755. **Show all to continue** restored the full review and re-enabled confirmation in 755. Each review remained unapproved and was discarded. All thirteen inputs and both saved scan files matched their initial hashes, with zero operations.
- The packaged 755 helper passed seven existing bound-scan smoke checks, including mixed review and discard, duplicate scope, a disconnected source and rejection of a replacement.

The foreground run exercised local confirmation. The shared approval-only button uses the same check. Spoken VoiceOver, frame pacing, and running an actual cleanup tool remain outside this fixture.

[Before and after](../../dist/native/Comparisons/754-755/filtered-review.html) · [Verified foreground outcomes](../../dist/native/Comparisons/754-755/verification.json)
