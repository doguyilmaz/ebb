# A partially protected Trash

Build **0.8.628 (874)** shows the number of top-level items selected for permanent deletion before confirmation. A folder counts as one item and its protection applies to the entire branch. Review contents opens the names and protection reasons.

In older helpers a finding supplied its estimate for the entire Trash even when a protected folder would stay. When a review contains both kinds of items, 874 estimates the selected folders from the recorded scan and reads only direct-entry metadata for loose files. Shared loose files are counted conservatively. If a selected folder has no recorded size, the native review shows **Size unavailable**. The same applies to a partial review received from an older helper without a scoped estimate. The byte estimate confers no execution permission.

## Signed helper replay

Two isolated homes contained a 12 MiB file inside a protected folder and a 2 MiB disposable file alongside it. Both local helpers scanned their own fixture, prepared a review and required a separate approval before execution.

| Observed result | 873 | 874 |
| --- | ---: | ---: |
| Bytes in the review | 14 MiB | 2 MiB |
| Items deleted / kept | 1 / 1 | 1 / 1 |
| Operation status | Failed | Completed |

The protected file retained its SHA-256 digest in each fixture. The 874 history record contained the numbers deleted and kept and the 2 MiB estimate. The receipt records completion when all proposed removals succeeded and only reviewed keeps remain. New protection, an unexpected entry, an incomplete removal or a change to the checked contents can still prevent completion. A targeted test adds a file during execution and another applies a new protection to an originally removable entry. Both preserve the unexpected remainder and report the issue. [873 replay](../../dist/native/Comparisons/873-874/old.json) · [874 replay](../../dist/native/Comparisons/873-874/new.json)

## UI and resource checks

The mounted native confirmation shows the count, the permanent effect, the kept count and the action without opening the details. The captures exercise missing scoped sizes in light appearance and a known scoped size in dark appearance. Both use an approval-required plan. A separate rendered test checks the names inside Review contents. [Light appearance](../../dist/native/Comparisons/873-874/protected-trash-light.png) · [Dark appearance](../../dist/native/Comparisons/873-874/protected-trash-dark.png)

The Go suite passed, including the API schema check. The clean and server packages also passed with the race detector. The focused desktop run passed 54 tests. The web client passed its type check, production build and 92 tests.

A second local fixture contained 2,048 loose files and one protected file. Seven alternating review requests per signed helper followed one warm-up, discarding every plan. Median HTTP round-trip time including JSON decoding was 14.4 ms in 873 and 16.5 ms in 874. The partial review now performs a direct metadata pass for loose-file sizes. These timings cover review preparation on this volume. They do not measure a full disk scan, reclaimed physical space, or long-run memory. [Raw timings](../../dist/native/Comparisons/873-874/perf.json)
