# Link pages when comparing exact PDF copies

Build **0.8.327 / 573** puts a link button between two verified PDF previews. When linked, advancing either PDF or entering a page in its page field moves both previews. Turning the link off returns to separate controls. The link follows the current pair and survives exchanging keeper and comparison roles for those same two files.

| Before | After | Why |
| --- | --- | --- |
| In 572, advancing the kept preview left the comparison on its previous page. | Users can link the previews and turn pages with either existing control. | The same part of both documents is one action away. |
| A mixed pair had a generic unavailable-preview message. | The pane tells the user whether the format lacks a preview or the copy needs a fresh search. | It is clear which cases have a next step. |

The link does not open an idle preview. When the user explicitly loads the second PDF, it opens at the page requested by the first. Each pane validates its own recorded file before decoding. If a pane is still reading, a new linked turn supersedes the previous read. The visible page keeps its actual number until its replacement is ready. Removal still depends on the existing verified exact-copy review.

## Verification

- The foreground comparison used the same saved scan in isolated 572 and 573 bundles. It contains three exact five-page PDFs and a separate PDF and unsupported-extension pair. In 572, the first arrow advanced only the kept side. In 573, the unopened preview stayed idle when linking was enabled. Loading it took both panes to page 2. The comparison arrow took both to page 3. Entering 5 in the kept page field took both to page 5.
- The enlarged view kept both pages and the link in place. Exchanging keeper roles preserved the link. Unlinking let the comparison move back to page 4 while the keeper stayed at page 5. Moving to the third copy reset the link for the new pair. The mixed pair showed the format explanation with no link control. The five fixture file hashes and both saved scan files matched after closing the two apps.
- 73 focused XCTest cases passed. The one opt-in case ran separately using the exact 573 helper and verified native folder and reference discovery, guarded PNG/PDF previews, exact-keeper review, approval enforcement, and Trash/Undo on owned files. The bound scan and replacement recovery probe also passed. The 573 bundle passed strict deep signature verification. The 572 bundle matched its saved fingerprints.
- The mounted pagination tests check light/dark and 100-, 220- and 480-point preview heights. The link tests cover stale file identity, late unregister, unopened panes and replacement of a pending page read. The live comparison checks settled behavior. Physical frame pacing and spoken VoiceOver remain separate checks.
- The full Swift suite passed 985 XCTest and 309 Swift Testing cases. Seven opt-in XCTest cases were skipped in that run. Cleanup removed 1.77 GiB of owned build and test scratch plus the two QA preference/cache domains. Both prepared comparison apps remain available.
