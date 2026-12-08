# Expanded folder navigation

Source: `f93dc80` on `feat/native-redesign`. Candidate: `0.8.83` /329. This is a focused readability/interaction correction, not acceptance of the overall product redesign.

## Reproduction and correction

The signed328 isolated app reproduced a visible defect at `SampleDisk/.npm/_cacache/content-v2/sha512`: expanding the Rings map split SampleDisk, _cacache and content-v2 across lines, although a large part of the toolbar was empty. The expanded toolbar gave its empty navigation-feedback view flexible width beside the breadcrumbs. Native borderless button titles also wrapped despite the modifier on the outer button.

Opening feedback now occupies a reserved region in the existing title row beside Restore layout. The path and map controls retain their own row. Breadcrumb labels explicitly keep a single line, truncate in the middle when necessary, and prioritize the scan root and current folder. Earlier ancestors remain accessible through the existing menu; path mapping, navigation requests, chart geometry and deletion authority are unchanged.

## Verification

- The new mounted regression reproduced the old defect before the fix. It covers three short/deep/long paths, two pane widths (888 and 1068 points), light/dark appearance and idle/opening state: 24 rendered states.
- It requires readable root/current-folder text and aligned one-line path/control labels. Raw rendered bytes must match for the navigation row and Restore layout region across idle/opening. The native chart frame must remain exactly equal and inside the pane.
- The first fixed run exposed six approximate OCR-box differences for Restore layout when nearby feedback changed text recognition. Inspection showed unchanged painted controls. Those approximate coordinate assertions were replaced by the stronger exact pixel-region comparison; text presence/line alignment assertions remain.
- Final focused run: **10 XCTest functions passed**, zero failures, covering expanded breadcrumbs, existing normal Browse hierarchy/list alignment, path mapping, navigation ownership and retained-map accessibility admission. Web assets were rebuilt from the frozen lockfile for the bundled helper.

Mounted evidence (not live screenshots): [before](images/browse329-expanded-before.png), [opening feedback](images/browse329-expanded-opening.png), [long paths in dark appearance](images/browse329-expanded-long-dark.png).

## Packaged replay and cleanup

The final signed candidate and isolated QA copy passed strict/deep signature verification. The first packaging attempt completed Swift release compilation but stopped because the previously recorded Go toolchain path was absent. Restoring the required Go 1.26.11 toolchain and dependencies allowed the same source to package successfully. No prior bundle was replaced by the failed attempt.

Live 329 verification reopened the exact sha512 path in Rings, expanded it, and visibly confirmed the complete one-line trail. The earlier-folders menu opened .npm; changing to Blocks and pressing Command-Up returned to the root while expanded; Escape restored the regular layout with Blocks retained.

The unchanged328 Cleanup implementation was also replayed in 329: permanent-removal impact and the exact node_modules path appeared together, Open list showed the correct singular count, and Overview returned to the same item. The installer review contained only Setup-2.3.dmg at its exact authored location, with unchecked acknowledgement and disabled Trash. Discard left files unchanged. Checking the installer, opening Locations, returning to Overview and clearing selection preserved then cleared the selection correctly. No Trash, permanent deletion or service control was executed. The authored installer hash remained unchanged.

[Machine-readable evidence](native-expanded-folder-navigation.json) records final package hashes and live checks. All 57 prior comparison packages remained byte/identity/signature unchanged; the isolated QA package was intentionally updated, and the new 329 package was added. QA is closed. [Cleanup evidence](native-breadcrumb-329-cleanup.json) records removal of approximately 1.01 GB of owned Swift build/render outputs, reinstalled web dependencies and generated web assets, after retaining three representative renders. Tracked files and all app packages were preserved; shared caches were not deleted. The scratch root is gone, so future builds must allocate a fresh owned directory.

This proves the specified settled navigation and layout states, not physical frame rate, trackpad response or absence of leaks. The broader premium composition/branding, reference functionality, duplicate similarity/scopes, cloud/external safety and measured physical smoothness/leak work remain open. A further observation to investigate: Storage and the footer still present the last scan’s free-space value as available/free after disk conditions change; confirm the source/freshness policy before choosing a refresh or labeling correction.
