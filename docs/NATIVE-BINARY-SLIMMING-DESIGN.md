# Native architecture inspection and future binary slimming

The first delivered part is read-only architecture metadata for a selected application's main executable. Binary slimming, its approval and exact-original recovery are **not implemented**. This remains a product feature to complete, not a claim of Mole parity.

## Evidence that determines the boundary

[Apple's universal binary guide](https://developer.apple.com/documentation/apple-silicon/building-a-universal-macos-binary) describes architecture slices. [TN3126](https://developer.apple.com/documentation/technotes/tn3126-inside-code-signing-hashes) says architectures have independent CodeDirectories. The [code signing guide](https://developer.apple.com/library/archive/documentation/Security/Conceptual/CodeSigningGuide/Procedures/Procedures.html) distinguishes executable/nested-code signatures from resource seals.

An authored disposable `1.0.0` app was built from `int main(void) { return 0; }` for arm64 and x86_64, merged, and signed ad hoc. The fixture was never executed. Each candidate starts from a separate original copy; `lipo -thin arm64` changes exactly one file. All retained arm64 CodeDirectory hashes remain the same, without re-signing:

| Changed file | Strict, deep, all-architecture bundle verification |
| --- | --- |
| `Contents/MacOS/Main` | Pass |
| `Contents/Helpers/Helper` | Pass |
| `Contents/Resources/ResourceTool` | Fail: sealed resource modified |

The original also passes. Thus retaining a Mach-O slice signature does **not** establish that modifying that file preserves its containing app. This is a controlled development experiment, not a finding in an existing shipped application or a general compatibility assessment. Developer ID, notarization, receipts/DRM, real third-party updates, nested frameworks and launch behavior were not validated. No reference code was imported or run.

Fixture tools run with network denied, writes limited to an owned root plus `/dev/null`, an explicit empty-environment allowlist, 45-second command timeouts, 30-second CPU limits, 64 MiB file limits and 128 descriptors. AS/DATA memory limits were rejected by this host before execution; no total memory limit was enforced. These are authored fixtures, **not a complete security-audit execution sandbox**. Setup failures are recorded separately from product behavior.

## Current read-only implementation

The Swift actor reads bounded Info.plist metadata and only Mach-O headers through no-follow, nonblocking, close-on-exec descriptors. It retains and rechecks the descriptor chain, file stamps and selected metadata. Standard `/var` and `/tmp` aliases are admitted only when their exact OS targets match; arbitrary bundle/parent/descendant aliases, FIFOs, special and dataless files are refused. An external writer is not locked out: this is checked observation, not an atomic filesystem snapshot or modification authority.

Fat 32/64 tables and both byte orders are handled, with at most 64 slices. Count, table, alignment, reserved words, ranges, overlap, duplicate identities and table-versus-thin CPU identities are checked. Unknown CPU values remain unknown. Executable payloads and load commands are not read or validated. Header reads are below 4,400 requested bytes; Info.plist is separately limited to 1 MiB. Bounds do not guarantee a hard filesystem I/O deadline or bound Foundation plist parser allocations.

The architecture section is separate from earlier signing observations and never extends a removal approval. Current main-executable metadata is checked against the selected bundle identifier, declared executable and supplied version. Prior observations ask for a current check. Page tasks own cancellation; a late result cannot overwrite a newer app. The view explains that helpers, plug-ins and macOS may impose additional requirements. File sizes are logical executable/slice sizes, **not reclaimable or immediately free disk space**. Wrapped iOS bundles and unsupported layouts currently show unavailable.

## Required work before exposing slimming

1. Inventory signed nested code and resource sealing relationships. Keep encrypted, receipt-sensitive, Apple/system/protected, shared and unsupported layouts out of an executable plan. Establish exact host CPU/subtype and user intent, including Intel/Rosetta helper workflows.
2. Capture a fresh per-app source identity and all participating files, verify existing signatures offline across every architecture, and check current execution/launch state. A process check alone is not an atomic fence against another launch or updater.
3. Prepare an owned copy/clone with a storage budget. Copy retained slice bytes exactly; never strip or replace a developer's signature with an ad-hoc signature. Validate the complete candidate and relevant containing seals before any publish.
4. Design an atomic, identity-checked publish and rollback protocol that survives cancellation, crashes, external app updates and insufficient disk space. Retain an exact original with a separately checked restore record. A failed final verification restores the original; failure to restore must be explicit and recoverable.
5. Review the exact app, removed architectures, logical byte change and consequences before applying. Retaining the original can increase allocated space until it is discarded; APFS clones and logical sizes do not prove a physical free-space gain. Distinguish retention, restoration and permanent disposal.
6. Prove these boundaries with owned fixtures before real-app changes. Validate Developer ID/notarization/update behavior and live UI separately. Do not offer a bulk action or advertise general compatibility from this ad-hoc fixture alone.
