# Native workspace refresh and saved reviews — 0.8.25 /271

A healthy native connection now stays usable when its saved-review list is delayed or unavailable. Status and the current page refresh independently; review errors live in the review panel. A replacement connection can start its own refresh immediately instead of losing that request behind an old global busy flag. No feature, server API or cleanup execution path is removed.

## Reproduced behavior

Seven XCTest functions exercised the actual EbbClient/URLSession with an owned URLProtocol transport. Five functions failed with twelve assertions on the original code. A review-list 503 changed a healthy connection to `failed`; the same 503 blocked status/page refresh and appeared as a global alert. A held review response also kept a usable Settings page unpublished within the one-second fixture observation. A second connection's refresh returned without reading its status because the old connection owned the global `refreshing` flag. A successful review read retained its earlier read error. Essential status failures passed their original checks and continue to refuse opening/report a refresh error.

The failed log remains separate from passing runs. An initial test compile required moving an awaited actor read out of an XCTest autoclosure; this is a fixture correction, not a product defect. The one-second held-response assertion is not a measured startup or latency percentile.

## Changes

A workspace refresh belongs to its captured connection and request object. Calls for that same connection share its task and request one repeat. A new connection cancels/retires the old request instead of waiting for it; old completion cannot clear the new owner. Stop and reconnect cancel owned refresh work. The global refresh task is owned by the store, so one caller disappearing does not cancel a shared workspace update.

Saved-review loading has its own background task and read identity. Opening finishes after the essential connection setup, independently of that review-list request. Review-list delay/failure does not block status or page publication. Its phase distinguishes unknown/loading from a successful empty list, retains the last list during failures and clears a recovered read error. A chosen-review error stays visible until another attempt or explicit panel retry; a background list success cannot silently erase that action's explanation.

| Before | After | Why |
| --- | --- | --- |
| Review-list 503 closes a healthy connection | Connection stays ready; panel offers review retry | Keep disk tools usable while one auxiliary surface is unavailable |
| Status/page await the saved-review response | Independent request owners and publication | Show usable results while the list is still loading |
| Old global refresh flag swallows a new connection's request | Per-connection task and identity-checked completion | Refresh the connection the user is actually using |
| Old read error remains after a successful reload | Typed read phase, separate chosen-review error | Clear recovered errors without hiding a failed action |
| Unknown/loading list says there are no saved reviews | Explicit checking state; empty only after successful read | Avoid false empty feedback |
| Raw diagnostics expand the panel and move rows | Reserved status row and bounded selectable Details | Keep the current list readable and stable |

## Verification and limits

[Machine-readable evidence](native-workspace-refresh.json) records final counts, exact package hashes, retained component images, cleanup and logs. Fifteen new workspace functions cover the reproduced failures plus initial/background ownership, actual stop with held reads, same-client coalescing, chosen-review/read-error distinction, late review failures, cancellation and new-owner retention. Two layout functions cover empty/cached state geometry in both appearances and long diagnostic scrolling.

The final release suite passes **228 XCTest +149 Swift Testing functions (377 total)**. Twenty-six nonvisible AppKit/SwiftUI renders cover six empty and six cached-list states in both appearances plus the long Details component. Empty panels remain **420×266**, cached two-review panels **420×374**, and the list frame stays identical across the six states for each population. Details remains **390×220** with scrollable content. Retained examples: [ready](native-review-queue-ready-light.png), [checking](native-review-queue-checking-light.png), [cached list loading](native-review-queue-loading-dark.png), [cached list error](native-review-queue-cached-error-dark.png), [empty read failure](native-review-queue-empty-error-light.png), [long details](native-review-queue-details-light.png).

The exact packaged helper passes native integration, foreground-process handoff and Demo service-review checks. The candidate and closed isolated QA copy pass strict deep ad hoc signature verification. The preserved 7 MiB installer fixture remains byte-identical. Owned completed build/render directories are removed after all jobs exit; package hashes and removed allocated bytes are recorded in JSON.

No live external UI was driven: computer use again returned a native pipe startup failure and unavailable browser host. Component geometry/renders do not prove live pointer/keyboard/popover placement or trackpad smoothness. Health/duplicate discovery remain part of existing initial connection setup; this wave makes the saved-review request independent, not every startup operation. No new full-app startup/FPS, scan-throughput, leak-free lifetime, complete-security, automatic legacy migration or App Store readiness claim is made. Installed apps/services and user data remain untouched; integration probes use disposable fixtures.
