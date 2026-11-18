# Background helper controls and conflicting labels

Prepared **0.8.157 /403**, source `bb3be8d`. In 402, two differently named, owned plists with the same unloaded label still yielded a status and a Pause or Resume review. Adding a second plist after approval allowed the injected executor to receive both Resume mutations. Those two regressions failed eight assertions before the change. The executor records requests and never starts or changes a real service.

The control path checks the per-user and shared LaunchAgent directories by exact declared label. It verifies the selected definition around the file check and around the asynchronous session read. It repeats the check before each mutation and before publishing a confirmed result. A conflict blocks a fresh review and a previously approved request. A shared conflict injected after the first Resume request stops the next step and preserves partial-change feedback. Distinct labels can still be checked and ordinary reviewed Pause/Resume still operates through the existing account-scoped requests.

Verification opens directory-bound descriptors. It does not follow candidate plist links. Directory identity is checked across the bounded enumeration. Each source is capped at 2,048 entries, 256 plists, 1 MiB of data and 64 KiB per plist, with a three-second read window per verification pass. Incomplete coverage keeps controls unavailable without inventing a second configuration.

The inspector shows the conflicting plist path, a Finder affordance and Check again. The list frame stays fixed across the conflict state, and its footer has no Pause or Resume action. Changing selection clears the conflict evidence for the earlier helper. [Native inspector](images/background-label-conflict-403.png).

Twenty-four focused runtime tests and eight focused state/layout tests passed. The desktop renders include both appearances and both sampled widths. These cases exercise owned file fixtures, injected session replies and native rendering. Live registration checks, system and managed job sources, real input/VoiceOver and historical cleanup with current ownership proof remain open.

The isolated 403 app started and closed its own packaged helper without creating a scan. The exact helper passed the installed-app inspection and reviewed Trash/Undo probe. All 30 Go test packages passed, the app signature verifies, and 645 files across 129 earlier comparison bundles match their original hashes.

The full Swift run passed 1,029 tests (783 XCTest and 246 Swift Testing), with six optional XCTest cases skipped. The owned build, intermediate renders and isolated launch copy were removed after process and directory identity checks. The removed tree accounted for 1,449,521,152 allocated bytes. Builds 402 and 403 still pass strict signature verification.
