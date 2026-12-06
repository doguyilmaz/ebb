# App metadata cache lifetime

The engine previously stored metadata under `(path, modification time, size)` in a process-global `sync.Map`. Every update created another entry and removed apps remained cached indefinitely. The cache now keeps one current record per path, evicts least-recently-used entries above 1,024 paths, and serializes its short map/list operations. Plist reads remain outside the lock.

A regression fixture replaced an Info.plist atomically while preserving its byte count and modification date. Before the fix, `readInfo` returned version 1.0.0 after replacement with 1.0.1. The key now also includes device/inode identity, so that replacement invalidates the old metadata. This is cache freshness, not a claim that metadata is an authorization identity or an anti-tampering mechanism.

Validation: 8 app-package tests under the race detector, including 8 concurrent workers updating a bounded cache; 113 app/planner/executor tests. The atomic replacement regression was observed failing before the identity-key change. No live app files or installed service were changed by these checks.
