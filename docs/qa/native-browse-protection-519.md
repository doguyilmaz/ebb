# Show folder protection before cleanup selection

Build **0.8.273 /519** shows saved folder protection in Browse charts, file rows, search results and file details. A protected item and a parent that contains one get distinct explanations. Both use the same path matcher as cleanup. The engine still checks live filesystem identity and removal eligibility when it prepares or executes a review.

Saving a protection change through the service refreshes open Browse results. An open detail sheet keeps its bounds and disables cleanup selection while the updated explanation loads. A previously selected protected item can still be removed from the selection. A subsequent read also sees direct settings-file edits. Those edits do not emit a service event.

## Verification

- The live native session opened the `Projects` detail sheet before saving the rule from a separate client. The sheet kept the same dimensions and its Finder action stayed in place when the explanation appeared. The Rings chart and List showed the rule for `Studio [A]`. The `Studio A` checkbox produced a review for that exact path. The review was discarded.
- The final signed helper confirmed the saved scan ID, small-file protection, an empty search result, and a mixed review that blocked only the exact protected path. The test files retained their original bytes and the operation history stayed empty.
- The complete Swift package passed 1,230 checks with seven fixture-dependent skips. The affected Go packages (`app`, `server`, `clean`, `api`, `tree`) passed with the race detector on macOS. The web client passed type checking and 18 API tests. Build 519 passed deep signature verification and build 518 retained its hashes.

## Warm search measurements

The existing one-million-entry benchmark used three samples per query with a limit of 30 and the default rule list. Timing varies between runs. These measurements cover search projection and allocation, with provider I/O and frame pacing still open.

| Query | Median ms in 518 | Median ms in 519 | Bytes allocated in 518 | Bytes allocated in 519 |
| --- | ---: | ---: | ---: | ---: |
| Common text | 29.96 | 26.38 | 38,504 | 35,120 |
| Rare exact text | 32.39 | 32.50 | 4,017 | 4,992 |
| Prefix glob | 20.18 | 19.77 | 38,464 | 35,080 |

Result capacity is set from the number of matches. Frequent queries allocate less despite carrying the optional protection field. Rare queries still pay the cost of reading the current configuration.
