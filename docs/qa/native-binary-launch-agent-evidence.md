# Binary LaunchAgent evidence in Left behind

Prepared **0.8.176 /422** from `2f42be7`. Native integration evidence uses test source `b1523af`.

Build 421 omitted differently named binary LaunchAgents even when their declared executable pointed inside the removed app. The regression reproduced this for a per-user `Program`, a per-user `ProgramArguments` array and a shared `ProgramArguments` array. A name-matched binary plist appeared as a recorded declaration without the earlier-path association.

The same bounded inspection now reads binary property lists in process. The configured executable must be an absolute path inside the exact earlier bundle. A direct `Program` or the first string in a valid `ProgramArguments` array can supply that reference. A different adjacent bundle, conflicting program and argument, alternate root or managed `BundleProgram` does not establish this path relationship. Extra arguments remain private.

Left behind displays the candidate in Kept with the service label, configured program, plist path and reason. Shared plists identify their all-users scope. The binary reference is evidence about the declared path. It cannot produce an earlier executable verification, a registration claim, a service operation or a removal selection. Existing XML verification and explicit review still use their original proof and rechecks.

The scan retains its existing per-directory and per-file bounds. Per-user historical discovery checks at most 256 additional plists and reads at most 1 MiB for that pass, with a 64 KiB limit per plist. Named matches run first. A separate occupied-directory test verifies that the cap reports partial coverage and preserves named evidence.

## Validation

All 30 Go test packages passed in the serial run with the system temporary directory. A prior custom temporary directory produced scan/restore test failures, and the parallel retry reported one FSEvents delivery timeout. The serial retry passed those tests. The focused race tests and vet passed across the four affected Go packages. Twenty-one mounted Swift tests passed, including kept-file search, explanation, light and dark rendering and retained selection.

Three alternating owned probes per packaged helper produced nine absent-app inspection requests per build. Build 421 ranged from 352.2 to 505.5 ms with a 387.8 ms median. Build 422 ranged from 354.0 to 456.3 ms with a 414.7 ms median. These overlapping fixture timings include endpoint and inspection waits. They leave large-library scan pacing open.

The exact build 422 helper refused explicit review of the binary plist, preserved every helper file and allowed the approved data-only Trash and byte-exact Undo. The installed-app probe passed. The native observation-store probe checked the same packaged helper through FSEvents, decoded the earlier-path evidence into the searchable Kept presentation, verified empty initial selection and retained the binary plist byte-for-byte while restoring the selected test preference. No fixture service was registered and no global scan ran. Foreground pointer and VoiceOver traversal remain open.

Strict signing and version checks passed. All 740 fingerprints across the 148 previous packages matched. Idle owned scratch was removed after the test processes exited, releasing 1,375,539,200 allocated bytes.
