# Native command connection and settings ordering — 0.8.24 /270

This wave fixes confirmed stale-response behavior in the existing native application. It keeps every action and page; no cleanup execution, Go API, web UI layout or installed service is changed.

## Reproduction

Eleven native functions held real EbbClient/URLSession responses with an owned URLProtocol transport, changed the active connection, then released the old response. Ten functions failed with 27 assertions before the guards. The actual `reconnect()` entry reproduced an outstanding settings read replacing the current settings. Other cases showed old scan status replacing the current root, old duplicate start/stop/completion replacing the current search and clearing progress/cache, old errors replacing the current message, and a retired capability read continuing to post a plan. These are UI/state correctness findings; no file removal occurs in the fixture.

A separate same-connection test held a settings read, completed a successful save, then released the read. The original read replaced `/saved` with `/before-save`; one function failed with one assertion. The failed logs remain separate from the passing runs. An intermediate test compile required correcting argument order in the fixture; it is not counted as a product defect.

## Resulting behavior

Each command checks its captured connection and cancellation before publishing a response, continuing a dependent request or reporting an error. Busy/scan-command cleanup belongs to that connection. Shutdown retires the connection and command presentation before awaiting native helper shutdown, so later responses cannot reanimate the closed session. The ordinary reconnect guard still refuses to interrupt a command being reviewed/executed.

Live events carry their source connection into the receiver. Duplicate completion verifies ownership after fetching its result, so it cannot clear the new search's progress or loaded page. Settings reads and saves use separate identities: a newer save invalidates older reads, and a successful save retires reads still pending at completion. A read started during a save cannot make that successful write claim failure. The Settings page uses the same read ownership for values and errors.

| Before | After | Why |
| --- | --- | --- |
| Old scan acknowledgement continues to fetch/reconcile status | Connection and cancellation checked at each awaited boundary | Keep the current root, result and command state |
| Old duplicate result clears a newer search and progress | Result, event source and completion cleanup checked together | Preserve the current operation |
| Old settings read/save success or failure publishes after reconnect | Captured connection owns value, error and saved outcome | Avoid false saved feedback and stale preferences |
| Held settings read overwrites a later successful save | Separate read/save identities and explicit read retirement | Keep confirmed saved values authoritative |
| Retired capability response posts a plan and changes capabilities | Check ownership before using capability or making the dependent request | Stop an abandoned preparation from continuing |
| Shutdown leaves pending command presentation until callbacks finish | Retire connection and command state before awaiting shutdown | Keep reopening and late callbacks independent |

## Verification and limits

The [machine-readable record](native-command-ownership.json) holds final counts, exact package hashes, logs, preservation checks and cleanup. Sixteen new functions cover the failing cases plus app/duplicate capability variants, actual shutdown with a held command, obsolete event sources, cancelled scan/stop/search/plan commands, current successes and errors, Settings-page stale success/error, and a read during a successful save. They use owned in-memory request fixtures and do not operate a real service or user files.

Go and TypeScript sources are unchanged from build 269, where the full Go suite, 78 web tests and typecheck passed. The embedded web bundle is rebuilt with version 0.8.24. The final native release suite passes **213 XCTest +147 Swift Testing functions (360 total)**. Existing component geometry and ownership/lifecycle checks rerun; no new image export is retained for this state-only change. Exact package integration/handoff/review checks are recorded in JSON.

The exact packaged helper passes native integration (including reviewed Trash/restore and duplicates in disposable data), foreground-process handoff and Demo service-review probes. Candidate and closed QA-copy strict deep ad hoc signatures pass. The 7 MiB installer fixture remains byte-identical; the installed service and running comparison app are preserved. Completed SwiftPM intermediates are removed after all jobs exit; exact bytes and hashes are in JSON.

No new live GUI observation is claimed: computer-use returned a native pipe startup failure and unavailable browser host earlier in this turn. The prior service component geometry/evidence remains in [service review QA](native-service-review.md). This wave changes request/state ownership, not visible layout or animation. It does not establish whole-app FPS, scan throughput, a leak-free lifetime or complete security coverage. An already accepted server mutation can continue after its UI task is cancelled; it is never automatically replayed or undone here.
