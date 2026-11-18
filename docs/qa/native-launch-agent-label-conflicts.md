# LaunchAgents with the same service label

Prepared **0.8.155 /401**, source `2b94162`. In 400, an owned per-user LaunchAgent had a verified program inside the selected bundle. A second plist with a different filename and the exact same `Label` left the first plist eligible and its previous proof valid. The fixture baseline failed both assertions.

The inspection checks declared labels in the same per-user LaunchAgents directory, including differently named and binary plists. A duplicate keeps the matching location out of removal and supplies the other plist path. Kept shows the reason and the path, and both file searches match it. The app reports the collision as an observation of two configuration files. The unrelated configuration does not become an app removal target. [Native detail](images/launch-agent-conflict-401.png).

The additional pass reuses the 256-file, 1 MiB read limits. It refuses to follow a linked plist and retains the verified candidate when the label check is incomplete. The regression verifies that incomplete coverage does not invent a conflict path. Matching uses the exact recorded label. When several files declare it, the other path displayed for each row is deterministic. Fresh review uses the same inspection checks, including when changes occur after approval.

The exact packaged helper refused execution when a binary same-label configuration appeared after approval. Both plists retained their bytes. A recheck showed the second path, blocked a new review and allowed the first reviewed plist to move to Trash and return byte-for-byte after the test removed only the second fixture. The exact absent-app probe also passed, including its historical plist retention, explicit data review and Undo. The 14 installed-app inspection requests in this fixture run ranged from 36.6 to 63.0 ms with a median of 42.3 ms. These figures include waiting for inspection and do not estimate a real library’s latency.

The app package passes strict code-signature verification. All 635 checked files from 127 earlier bundles match. An isolated copy started the exact packaged helper without creating a scan, and both processes exited normally. All 30 Go test packages, three affected Go race suites, targeted three-repeat race check, nine focused Swift functions, TypeScript typecheck and all 80 web tests passed.

The first full Swift attempt had one process-runner fixture report that its child did not start in time. The unchanged test passed in the separate eight-test process-runner suite and in the full rerun. The final standard run passed 1,023 tests (778 XCTest and 245 Swift Testing) with six optional XCTest cases skipped.

This verifies file evidence in `~/Library/LaunchAgents`. It leaves login-session registration, shared/system directories, larger library performance and historical cleanup with independent ownership proof open. The test fixtures were never loaded as services. Live pointer and VoiceOver are still open on this host without Accessibility input.

The owned build, web dependencies, render scratch and isolated launch copy were removed after their owners exited and the directory identity and open-file checks passed. They accounted for 1,833,005,056 allocated bytes. The 400 and 401 bundle signatures passed after validation.
