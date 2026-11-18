# Storage first frame and partial reads

Prepared **0.8.152 /398**, application source `f1394ae`. A saved scan previously rendered the first-scan welcome before its first read. The dashboard then waited for all five main responses. Holding the age response caused the capacity and map expectation to time out after two seconds. Returning 503 for ages left both results absent and presented a global error.

Storage now mounts the saved scan’s dashboard immediately and can use capacity recorded in that scan. Capacity details, folder map, findings, file ages, shortcuts and comparison publish independently. Each view distinguishes waiting, unavailable and loaded-empty states. The controls remain in place and enable when their data arrives. The footer retries unavailable details without rereading successful sections. A forced refresh that partly fails also makes those details retryable. A late response is dropped when its page, connection or saved scan changes.

The mounted regression held the age response until the real store had published the other reads. The map was usable during the hold and retained the same AppKit view and viewport after release. The three heading regions retained identical painted pixels. The 503 and forced-refresh tests verify that only `/ages` is reissued on Retry. The replacement-scan test verifies that an older response cannot publish on a new result at the same root. These exercises establish ordering and geometry under a controlled read, without a production latency or FPS claim.

Mounted views: [old first frame](images/storage398-before.png), [age response held](images/storage398-age-pending.png), [age unavailable with Retry](images/storage398-age-failed.png).

An isolated copy launched with its packaged helper and the existing scan of 96 authored files. It retained the scan identity and returned all six Storage reads, including the comparison tied to that snapshot and the map of 12 folders. The app and helper quit normally and the 96 file hashes matched. The host did not grant Accessibility input. Physical pointer input, VoiceOver speech and frame pacing remain open.

The signed preparation retained all 620 checked artifacts from 124 previous bundles. All three Storage regressions and the 245 Swift Testing cases passed. The full XCTest runs exposed unrelated layout failures in Connections text detection and in the Settings space-reminder field. Both checks passed in the subsequent [first-scan checkpoint](native-first-scan-feedback.md).
