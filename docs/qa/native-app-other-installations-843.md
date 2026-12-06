# Distinguish copies during Apps removal

Apps shows matching installations in **App details** once the file check has recorded them. Earlier results carry the existing **Earlier check** label. The removal sheet shows the selected path and **This copy moves to Trash**. **Other installs** opens the exact locations of the matching bundles outside the proposed actions. Opening that list leaves the approval controls in place.

The helper records same-identifier installations from the catalogue it already checks for shared files. It excludes the selected physical bundle, returns at most 12 catalogue matches and performs no additional filesystem read for this presentation. A matching identifier is catalogue evidence. The proposed item list and the existing approval and execution checks still determine what moves. A match inside a planned folder cannot appear under the statement that it is outside the review.

The local regression fixture has two installations with the same identifier, a same-name app with a different identifier and no related files. The catalogue records only the second installation. The review targets precisely the chosen bundle and refuses both other paths. Separate tests cover the folder boundary, stale App details, long multilingual copy names and long paths. Mounted light and dark checks verify the selected path and the new control in an 820-point review and measure the same confirmation position with and without matching-installation evidence.

All 42 focused native tests, the full Go package suite, the affected race checks, web type checking and 91 web tests passed. The previous packaged helper reached the new installation check and failed it as expected. Build 843 passed strict deep code-signature validation and all 18 packaged-helper checks, including the exact review targets, rejection of the other bundle, and Trash and Undo in the synthetic test home.

Foreground keyboard dismissal and spoken VoiceOver remain to be verified for the new popover.

[Mounted native comparison](../../dist/native/Comparisons/842-843/comparison.html) · [Packaged-helper checks](../../dist/native/Comparisons/842-843/helper.json)
