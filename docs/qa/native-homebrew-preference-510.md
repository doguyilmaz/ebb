# Remember the selected Homebrew installation

Build **0.8.264 /510** saves an explicit, validated installation choice. Homebrew shows the remembered prefix before it reads the inventory. The existing service revalidates the prefix before the first inventory read or review. If the prefix is unavailable, the workspace names it and offers another installed prefix when one is available. The inventory and review must identify the chosen executable.

## Verification

- The native fixture started with `/opt/homebrew` and aurora-tools 1.0.0. Switching to `/usr/local` showed 1.4.0. The update review displayed `/usr/local/bin/brew` and Escape returned to the inspector.
- After quitting and reopening, the fixture showed `/usr/local` with an unread inventory. The first action was a catalog review. It displayed `/usr/local/bin/brew`. The subsequent inventory still showed 1.4.0.
- A separate fixture exposed only `/opt/homebrew` and started with the saved Intel preference. Read inventory left the list empty and showed “/usr/local is unavailable”. Selecting `/opt/homebrew` explicitly loaded 1.0.0 and updated the stored preference.
- The native dependency disclosure expanded and scrolled through the 24th entry with Review update available. Selecting the second package and returning to aurora-tools restored the collapsed disclosure. The update sheet opened and Escape dismissed it.
- The Swift tests verify that automatic discovery leaves the preference unset, a remembered path is bound before the first read or review, a missing prefix cannot fall through, and a response with the wrong executable cannot open the review. The full run counted 931 XCTest cases with seven opt-in skips and passed 291 Swift Testing cases.
- Prepared app and fixture signatures verified. The integration sweep passed against the packaged helper. Build 509’s metadata, desktop executable and helper kept their original hashes.

The two installations and missing-prefix recovery use owned test inventories. Actual Homebrew package operations across two installations, cask management and custom prefixes still need separate verification.
