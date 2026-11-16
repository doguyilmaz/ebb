# Independent duplicate-folder inventory foundation

Source `4c2fc32723a179a3e8df35ea8f7a438cd5fd0ca2`. This is an internal foundation, **not an exposed or packaged standalone-search feature**. Prepared 0.8.86 /332 remains the latest comparison app. The full redesign/feature goal stays open.

## Implemented boundary

`walk.InspectWithPolicy` adds a policy only to private selected-path inspections. Excluded names/extensions/hidden directories and native synced directories become incomplete boundary nodes and are not queued for traversal. Existing full scans and existing unrestricted app inspections retain their previous policy. Every private tree keeps `FlagInspection`, so it cannot be serialized as a complete disk snapshot or expanded through normal incremental update.

An aggregate reservation tracks entries and name bytes before readers append them. The native reader reserves each bulk batch; the generic fallback reads directory chunks of at most 256 entries instead of first allocating an unbounded `os.ReadDir` result. Exhausting either limit cancels the owner context, drains work and closes directory handles. The public bounded-inspection call returns no partial result on limit/cancellation. These limits bound entry/name storage, **not total process RSS**; tree/queue/path/framework overhead also exists.

`dupes.InspectFolder` creates a separate engine-owned folder inventory without loading or saving the application's main disk scan. It applies existing duplicate exclusions and sets limits of 500,000 listed entries and 64 MiB of name data. It disables implicit materialization, verifies the selected local namespace and resolved path, rejects a file/leaf symlink/excluded root, uses four native workers and revalidates the selected namespace after listing. Replacing the selected directory invalidates later use. The returned tree/provenance fields are private; this object is discovery evidence, **not a content match or removal authorization**.

Current native location provenance refuses cloud/synced/mounted-root targets rather than pretending the optional-storage goal is implemented. Explicit provider/offline/disconnection/volume handling remains required. This foundation neither removes those requirements nor grants access beyond a future user's explicit chosen scope.

## Verification

Seven packages (`walk`, `tree`, `dupes`, `apps`, `clean`, `app`, `server`) passed 448 top-level tests, 667 passes including subtests, zero failures. Three opt-in native fixture/benchmark tests skipped. Focused race checks passed in `walk` and `dupes`.

New checks cover native/generic exclusion parity, no visits below excluded nodes, normal scan publication remaining available, private snapshot/update refusal, cancellation, entry/name limits, drained work/descriptors, native sync-root flags, concurrent reservation bounds, independent inventory summary and selected-root replacement. The first exclusion fixture attempted both `Library` and `LIBRARY` in one directory; default case-insensitive APFS creates only one physical entry. The fixture now creates a single uppercase spelling and retains the case-insensitive exclusion assertion. This was a fixture correction, not a relaxed product requirement.

A retained benchmark builds 2,000 authored small files in 40 folders. Three runs of ten iterations each on the current M2 Pro measured normal scan 1.72–2.12 ms/op and bounded inventory 1.77–1.94 ms/op; allocations were roughly 4.6 MB/op. This is a warm metadata-only fixture, not a speedup claim, cold-disk profile, content-hash benchmark or UI smoothness proof. The benchmark was added after functional/race checks and introduced no production change. Its owned files were removed by the test runner. No new Swift build or comparison app was produced.

## Follow-on integration status

Content matching, job/result ownership and the engine/API search capability are now implemented in `dd7d9dc`; see [matching and lifecycle evidence](native-independent-folder-matches.md). The original integration list below remains as provenance: items 1–2 and the API portion of 3 are covered by that follow-on. Native intake, private review/execution and end-to-end native verification remain open.

## Original integration requirements

1. Bind each candidate's native ancestry/identity around its content reads, then verify exact file content using the existing sampled/full digest machinery. Root provenance alone is insufficient file/content proof.
2. Give standalone jobs/results an owned, cancellable lifetime and reject late/replaced contexts. Keep the main saved scan intact. A restarted app must not infer removal authority from a persisted report lacking its private inventory/proofs.
3. Add explicit engine/API capability and native folder/file intake independent of `status.last.root`; expose enumeration versus content-check progress and truthful partial/expired states.
4. Connect review/execution to this specific private result and fresh keeper/target/location proof, preserving exact selection, approval, Trash/undo and no effects on unselected data. Do not feed private trees into normal scan persistence/after-clean updates.
5. Exercise the actual native pick/search/compare/review/discard journey. Live capture for earlier candidates remains pending; this backend work is not a visual redesign pass.

Perceptual image similarity, semantic PDF comparison, arbitrary reference files outside the search folder, optional cloud/external providers, stronger premium layout/branding and all other retained requirements remain open.
