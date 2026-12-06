# Find the first task in Quick Actions

| Before | After | Why |
| --- | --- | --- |
| The initial scan choice lived beside Refresh results, Service and Help. | The top of the panel shows the scan location and the next available scan action. | A first-time user can start with a disk or folder. Later visits show which location **Check for changes** applies to. |
| A running scan and the previous scan shared the same saved-path label. | The panel distinguishes the active location and progress, the last completed scan, and access or identity checks. | Changes to the old location stay separate from the active scan. The scan action is visibly unavailable while starting, scanning or verifying access. |
| Compact related tasks showed just the title. | Each entry shows a short description, including the photo and PDF comparison modes. | The user can tell where an action leads before opening it. |
| Arrow keys moved within the category column. | Down from task search enters the selected group. Right enters its tasks, Up and Down move between tasks, and Left returns to the group. | The keyboard path follows the two visible columns. |

The 91 focused Swift tests include a 520 × 445 pt panel for every group in light and dark. The layout checks read each task description from the actual render and verify that the scan choice precedes the task list. A long international path, a changed location and a held verification keep the footer positions fixed. A separate test checks that an active scan shows its own path instead of the last saved path. AppKit placement runs cover two trailing-edge window positions on the current display.

A re-signed debug app with an isolated home opened the real scan location sheet and cancelled without starting a scan. It opened Similar PDFs directly. From Manage apps, **Find a task** opened Spotlight with that group’s suggestions. Typing **compare photos** and pressing Return opened Similar images. After a real scan of the isolated home, the panel showed its exact path. **Check for changes** found the newly added fixture file and the same scan grew from six to seven files.

The packaged **0.8.598 / 844** passed strict deep signature verification and seven packaged-helper checks. A re-signed copy of the release with an isolated home moved focus from Find a task through the five Make room tasks with the arrow keys and opened Similar PDFs with Space. A second route returned from the task column with Left, switched to Manage apps with Down, entered its first task with Right and dismissed with Escape. Spoken VoiceOver and physical trackpad frame pacing remain open.

[Mounted panels and live comparison](../../dist/native/Comparisons/843-844/comparison.html) · [AppKit placement](../../dist/native/Comparisons/843-844/placement.json) · [Packaged-helper checks](../../dist/native/Comparisons/843-844/helper.txt)
