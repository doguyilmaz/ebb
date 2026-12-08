# Preserve sync protection when scanning a selected subfolder

Build **0.8.269 /515** carries an observed macOS sync boundary into a scan of its descendants. The directory walker already marked sync roots discovered within a scan. When a person directly selected a deeper folder, the corresponding ancestors were outside the tree. Browse and cleanup could then lose that signal for locations outside the conventional provider paths.

The scanner checks the selected namespace with the existing descriptor metadata reader before starting its full walk. The check stops at the first observed mount boundary, keeps positive evidence from the displayed path as well as the resolved path, and stops on cancellation. An observed sync root marks the selected scan's root in the existing snapshot format. Browse and search use that marker, and file review retains the files with a cloud-protection reason. A refresh that newly sees the boundary requests a full scan and leaves the published tree intact. [Apple XNU extended file flags](https://github.com/apple-oss-distributions/xnu/blob/main/bsd/sys/stat.h)

## Verification

- The isolated Go race run passed 14 focused test functions, with no external network, a read-only source checkout, and scratch-local state. It exercised a positive ancestor, an alias, a distinct mount, cancellation, snapshot persistence, refresh handling, Browse and search projection, protected and local review controls, and storage catalog routes.
- The saved-tree fixture projected the cloud hint onto the chart root, its file, and the same file in search. A removal review kept the file and named the synced location. The local control with the same folder shape remained eligible for review. The fixture only prepared plans.
- The broader Linux attempt hit source-copy setup errors and nine filesystem test failures. The focused rerun included the missing embedded rules source. The same nine walk and cleanup failures reproduced in a separate checkout of 514 in the same environment.
- All Go packages and test binaries compiled for Darwin. The prepared 515 app passed deep signature verification, and the prior 514 bundle retained its recorded hashes. Runtime behavior checks use the isolated fixtures above.

The native flag is affirmative evidence from macOS. Coverage of custom provider roots that do not publish it, already-saved scans before refresh, and live provider disconnections remains open.
