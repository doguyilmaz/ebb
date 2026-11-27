# Keep the open comparison when changing search options

Build **0.8.430 / 676** keeps the current Similar images or Similar PDFs comparison open when the folder or reference changes. The pickers show the next search options. The status line names the earlier reference, and Comparison details gives the exact displayed folder and reference paths. The comparison stays in its pane while a replacement runs and is swapped only after the new result passes validation. Failure and Stop keep the earlier result available.

Editing options leaves the current catalog usable for previews until the next search begins. A replacement still drains preview work and retires the previous catalog before starting another. Already displayed previews can stay on screen, and fresh reads from a retired catalog are refused. Results leave the display on connection replacement. The visual Stop button cancels its own search, including when an earlier comparison is on screen.

## Verification

The focused suite passed 190 XCTest cases and 3 Swift Testing cases, with 3 opt-in XCTest helpers skipped. The mounted PDF regression changes both search inputs at 900 points while page 7 and the candidate list are scrolled. The earlier-result label appears, the two viewport positions hold, and the current preview owner stays active. The state regression covers changes to both scope and reference, failure, Stop, retry and client replacement. The existing Exact copies layout test now starts with a fully visible row when verifying that the view holds its scroll position.

Both opt-in image and PDF integration probes passed separately with the exact prepared helper. They exercise the mounted native workspaces and reject changed, unowned or retired preview sources. The prepared app and its isolated foreground copy passed strict, deep signature verification. Their desktop executable contents matched after removing the embedded signatures from temporary copies. The bundled helpers matched byte for byte.

The foreground run selected candidate 2 of 7 in Harbor proofs, then used the native pickers to stage a different folder and a long reference filename. The original pair and selected row stayed on screen. The earlier-result cue and details identified the previous reference and folder, while the pickers displayed the new inputs. Starting the replacement published 127 new matches and the new reference path. All 136 fixture hashes matched after the run, and the helper reported no global scan.

## Resource sample

One foreground replacement on an Apple M2 Pro, macOS 26.7.1, with 128 locally generated 256 × 192 PNG files. `proc_pid_rusage` provided 135 samples over 13.95 seconds, starting before activation and ending after the new result settled. Memory columns show initial, sampled peak and final values.

| Process | CPU time added | RSS (MiB) | Physical footprint (MiB) | Disk bytes read | Disk bytes written |
| --- | ---: | ---: | ---: | ---: | ---: |
| Desktop | 42.11 ms | 134.77 / 141.73 / 141.45 | 56.25 / 65.24 / 64.39 | 565,248 | 0 |
| Helper | 2.19 ms | 20.42 / 22.56 / 22.56 | 7.84 / 9.22 / 8.47 | 114,688 | 0 |

The sampling window includes idle time and the foreground accessibility observation. This is a small local fixture. Long-session memory, physical frame pacing, VoiceOver and cloud-provider behavior remain open.

The isolated app and helper exited before cleanup. Identity and open-file checks allowed removal of the temporary build and fixture files, totaling 1.64 GiB of allocated space. Build 675's desktop binary, helper and Info.plist matched their original hashes. Prepared builds 675 and 676 remain available for comparison.
