# Plain filename search on warm saved scans

Build **0.8.369 /615** lets a lowercase ASCII substring match its stored bytes directly. On a miss, it reads the unchanged prefix before converting the part of the name that needs Unicode lowercasing. Names that already require folding at the start skip the initial substring probe. The conversion buffer still belongs to one query. The filename arena and ranked result order stay intact.

The initial rare-match CPU profile attributed 49.8% of recorded samples to lowering names. In the first paired trial a mixed-name miss was 5.6% slower. Skipping the early probe for names whose first byte needs folding resolved that result in the revised paired run.

## Paired benchmark

Apple M2 Pro, Darwin arm64, Go 1.26.11, GOMAXPROCS 4. Each fixture has one million stored files. The standard fixture is flat and uses lowercase ASCII. The mixed fixture has 400 directories with 2,500 ranked files each. The five name families rotate among lowercase ASCII, uppercase ASCII, Turkish I and Kelvin sign, CJK and accented Latin, and ASCII with glob punctuation. Each query asks for the 30 largest matches. Five paired repetitions alternate which implementation runs first, with 350 ms per timed benchmark. The recorded scan is already in memory in both variants.

| Fixture and query | 614 median | 615 median |
| --- | ---: | ---: |
| Lowercase, common substring | 27.01 ms | 9.61 ms |
| Lowercase, rare substring | 34.06 ms | 25.27 ms |
| Lowercase, no match | 27.92 ms | 17.81 ms |
| Mixed names, common substring | 57.68 ms | 50.90 ms |
| Mixed names, rare uppercase match | 76.91 ms | 53.76 ms |
| Mixed names, no match | 60.87 ms | 54.34 ms |
| Mixed names, Kelvin sign lowercasing | 57.44 ms | 55.14 ms |
| Mixed names, unmatched non-ASCII literal | 54.82 ms | 47.86 ms |

The lowercase queries used three fewer allocations per call. The mixed queries kept their allocation counts. In the mixed benchmark run the unchanged glob control measured 10.59 versus 11.25 ms. A separate six-pair glob-only control measured 10.69 versus 10.35 ms, with overlapping ranges. Host build activity continued during sampling. The measurements cover warm recorded search, with separate gates for OS-cold reads, physical scanning, resident memory and desktop frame time.

The flat workload is reproducible with `go test ./internal/app -run '^$' -bench '^BenchmarkSearchMillion$' -benchtime=350ms -benchmem`. The mixed names use the same seven-digit index in `cache-%07d.bin`, `CACHE-%07d.BIN`, `İstanbul-Kelvin-%07d.pdf`, `旅行-Álbum-%07d.heic` or `build_[log]?%07d.json`. The fixture ranks with `((index * 7919) % 1000000 + 1) * 4096` allocated bytes per file. It queries `cache`, `cache-0999996`, `not-present`, `kelvin`, and `東京`.

## Correctness

The optimized matcher is checked against `bytes.Contains(bytes.ToLower(name), []byte(strings.ToLower(query)))`, including valid and malformed UTF-8. Existing tests cover bounded ranking, equal-size ties, cancellation and detached subtrees.

- The differential fuzz run completed 135,895 inputs without a mismatch. All Go packages, the tree, app, CLI and server race suites, and `go vet ./...` passed.
- The two signed helpers produced equal results for 60 HTTP requests against the same one-million-file saved scan. The requests cover casing, Turkish I, Kelvin sign, CJK, accents, escaped glob punctuation, misses and limits of 1, 30 and 200. The scan ID and both saved scan file hashes matched before and after.
- The tested helper's SHA-256 matched the helper inside the prepared 615 app. The app passed strict signature verification, and the executable, helper and Info.plist hashes for 614 matched their baseline. Removed 465 MiB of owned build and benchmark scratch.
