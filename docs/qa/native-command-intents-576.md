# Quick Actions and Spotlight destinations

Prepared build **0.8.330 / 576** was exercised in an isolated macOS demo using the same saved scan as build **0.8.329 / 575**.

| Journey | Observed result |
| --- | --- |
| Open Similar PDFs, return to Storage, choose Find duplicate files | Build 575 reopened Similar PDFs. Build 576 opened Exact copies. |
| Search for `How can I compare PDF pages?` | Build 575 showed no matching tasks or files. Build 576 showed Similar PDFs and Return opened that mode. |
| Open Apps Updates, return to Storage, choose Remove or reset an app | Build 576 opened Apps Library so the user could choose an app. |
| Search for `update my Homebrew packages` | The Homebrew updates result opened Homebrew filtered to Updates. |
| Search for `cleanup.log` | Spotlight returned the scanned file by its literal name with its location and size. |

Focused package tests cover natural-language matching, unknown tasks, literal filenames and paths, the Similar images and files left behind destinations, and preserved navigation state. The packaged helper passed its scan binding smoke test. The demo file, saved scan and build 575 comparison files retained their SHA-256 hashes.

The full Swift package passed 988 XCTest cases and 309 Swift Testing cases. Seven XCTest cases were skipped. The delivered package passed strict code signature verification.

The foreground checks use a demo home with a small saved scan. They cover task discovery and navigation. Homebrew modifications, file removal and large-library frame pacing were outside this check.
