# First scan through cleanup review on a nearly full disk

The locally signed **0.8.506 /752** app ran in four isolated profiles with the same 192 MiB APFS image. The mounted **Studio Archive** had 8.1% free space and held four generated files. Each profile started without a saved scan. The test used the app's location picker and the native folder panel to choose the image.

| Appearance | Window | Route completed |
| --- | --- | --- |
| Light | 1380 × 900 | Welcome, Storage, largest folder, file details, review and return |
| Light | 1200 × 792 | Same route, with a pointer click to open the review |
| Dark | 1380 × 900 | Same route, with **Stop scan** observed |
| Dark | 1200 × 792 | Same route, with **Stop scan** observed |

The welcome workspace had no outer scroll area in any run. The six recorded window frames matched within each run. Storage showed **Low at scan** and **Project Archive** as the largest folder. Its Contents opened **Review Copy.mov**. Adding it to the draft gave a one-item review for the exact path and a proposed **Move to Trash** action. The item size was 50,331,648 bytes. The confirmation was disabled while the acknowledgement remained unchecked.

Discard returned to the same file detail. **Back to Browse** returned to Project Archive with Rings and the original checked file. All four payloads and both saved scan files matched their hashes after discard in each run. The helper had zero pending reviews and zero operations at the end of each run, then exited with its app.

[Four live walkthroughs](../../dist/native/Comparisons/First-use-752/index.html) · [Evidence by profile](../../dist/native/Comparisons/First-use-752/journeys.json)

The screenshots and accessibility observations cover the recorded stages and the two sampled in-progress states. Continuous presentation, spoken VoiceOver, and the public first-use screenshot remain separate release checks. The light minimum run also reproduced a bright system outline around the **Details** control when the sheet opened from a pointer click.
