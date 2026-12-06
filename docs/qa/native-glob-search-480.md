# Compound filename patterns on a million-entry scan

Build **0.8.234 /480** prepares filename patterns once per search. A literal prefix or suffix can reject a name before the matcher runs. For a leading star and fixed-width ASCII suffix, the engine checks the only possible suffix position with Go’s matcher. Ambiguous byte sequences and escaped patterns still use the full pattern. Invalid patterns keep returning an empty result.

The baseline CPU profile for `*[1-3]??.bin` attributed 62% of its samples to `path.Match` and the calls beneath it. The fixture uses a warm snapshot of one million files and requests the 30 largest matches. Five paired samples alternate the two test binaries on an Apple M2 Pro using Go 1.26.11.

| Pattern | 479 median | 480 median |
| --- | ---: | ---: |
| `cache-07[0-9]*.bin` | 78.52 ms | 18.55 ms |
| `cache-[0-9]*.heic` with no match | 215.04 ms | 8.21 ms |
| `*[1-3]??.bin` | 418.17 ms | 56.24 ms |
| `*.bin` | 10.39 ms | 10.25 ms |
| `cache` | 26.28 ms | 25.95 ms |
| `cache-0999999` | 31.97 ms | 32.04 ms |

The two selective patterns used 16 more allocated bytes per call. The broad pattern held at 11,016 bytes per call. The warm measurements cover the in-memory search and result materialization. Cold snapshot loading, filesystem walks, peak resident memory and foreground frame timing have separate verification needs. [Raw paired samples and allocation counts](native-glob-search-480.json).

The added cases run with `go test ./internal/app -run '^$' -bench '^BenchmarkSearchMillion$' -benchtime=300ms -benchmem`. Use the same benchmark file on both revisions for a paired comparison.

## Correctness

- The fuzz run executed 1,596,993 inputs. It found no mismatch with Go’s `path.Match` for the bounded glob inputs it checked. Seeds cover escaped punctuation, malformed classes, paths containing slash, Unicode ranges, invalid UTF-8 and starts inside multibyte sequences.
- Existing ranked-result tests compare the returned IDs with a complete search and sort. They also cover cancellation, detached subtrees, limits, empty responses and notes. Go tests passed in 30 packages. Five affected packages passed with the race detector, and `go vet` passed.
- The two signed helpers returned identical JSON for 33 HTTP requests, covering successful name and escaped-punctuation matches, Unicode, absent targets, malformed patterns and three limits. Each response retained the same scan ID. All 172 authored file hashes matched and neither helper created a review or a plan.
- The helper packaged in 480 passed the native integration sweep. Both app bundles passed strict signature verification, and the three recorded 479 hashes matched. The speedup applies when ebb uses the updated helper. A desktop connected to an older engine uses that engine’s search.
