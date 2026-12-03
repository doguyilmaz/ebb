# Browse after the disk has changed · 0.8.688 / 934

Open a saved folder in Browse → List after moving a scanned file, editing another, and replacing a scanned directory with a regular file. Build 934 keeps the last-scan details available and labels the affected rows. Current, verified items come first. An unverified entry contributes zero proposed cleanup bytes. A previously checked path is rechecked when the helper builds the review plan.

| Isolated packaged-helper replay | 933 | 934 |
| --- | --- | --- |
| Moved file | No recorded-issue field | Missing |
| Edited file and replaced directory | No recorded-issue field | Both changed |
| Previously selected edited and replaced paths | Both allowed into plan | Both blocked, zero proposed bytes |
| Unchanged file | Normal | Normal |

The two signed packages each scanned their own temporary source. On 934 a fresh scan allowed review of the new items. All five fixture file digests matched before and after the reviews. No removal was executed. A separate unit fixture simulated an unreadable entry. The full Go suite passed (30 packages with tests), as did race checks in app, clean and tree and 52 focused native tests.

The saved-tree comparison uses file kind and, for recorded regular files where available, modification time at whole-second precision. Same-kind replacements with the same recorded time can pass this check. Older helpers also omit these row observations. Actual cloud-provider outages, on-screen frame pacing and a full release resource profile require separate verification.
