# Keep Homebrew verification with its installation

Build `0.8.426 /672` discarded a pending package verification after a successful inventory read from a different installation. The status showed an installation change, and a later return to the original installation opened the general inventory. The package result could no longer be verified from its previous version. A regression test against the earlier implementation reproduced the lost result and retained-package selection failures.

Build `0.8.427 /673` keeps interrupted operations and inventory freshness under the reviewed Homebrew executable for the session. Reading another installation leaves the earlier result pending. Failed or mismatched reads leave the matching result pending. Switching back checks the installed inventory for that executable and reopens the exact package result, including when the package leaves Updates. Package actions require the successful read for the active installation.

The installation picker marks an available alternate installation with a pending result. Its **Verify result** menu item switches to that installation and reads its inventory. The inspector uses the recorded version with a read-again explanation while fresh inventory is unavailable.

## Native verification

The controlled Homebrew fixture reported the same formula in `/opt/homebrew` and `/usr/local`, with initial versions 1.0.0 and 1.4.0. Both simulated updates changed fixture memory to 2.0.0 and failed their final inventory reads. Each approval sheet named its corresponding executable. After switching between the installations, the menu offered **Verify result** for the pending prefix and reported the correct previous version for each result. The **Updates** filter remained in place and the verified formula stayed open. The second verification cleared the alternate-installation indicator.

The model regression also held an unreadable first installation while verifying the second. It checked that the unreadable installation continued to block review and that switching back after recovery verified its own version. Each fixture command was recorded once. All 66 focused XCTest and 54 Swift Testing cases passed, including Homebrew, Apps Updates and connection startup. A real dual-installation run and recovery across app relaunches remain open.
