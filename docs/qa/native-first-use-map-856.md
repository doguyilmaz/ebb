# Open the folder map as soon as the first scan is ready

Build **0.8.610 / 856** opens Storage when the first scan’s folder map settles. Capacity, cleanup suggestions and file ages can arrive in their existing spaces while the user explores. If a later read refreshes a visible dashboard, the earlier scan stays together until the replacement is ready or the existing deadline releases it.

The regression test holds the file-age response while the first scan’s map is ready. The baseline still shows the welcome screen in both tested sizes. On 856, Storage opens with an interactive map while the age response remains pending. The same native map view, its frame and the painted headings stay in place when the response arrives. The final run passed **54 XCTest cases** covering first scan, Storage, Browse, file details and connection startup.

## Signed first-use walkthrough

Four isolated copies of 856 scanned the same 192 MiB APFS image with **7.57% free**, in light and dark appearance at **1200 × 792** and **1380 × 900**. The signed 855 baseline also completed the dark minimum run. The light test copies explicitly opted into Aqua through their own Info.plist.

Each run started from the scroll-free welcome pane, scanned the source, opened the largest folder, switched to List and inspected the movie in **Project Archive**. The helper prepared exactly that path for **Move to Trash** at 51,380,224 bytes. The same-named movie in **Media Library** remained outside the review. In the four 856 replays the confirmation was disabled before acknowledgement and Discard returned to the same folder with the selected item still in the draft. All five original payloads and both saved scan files retained their inodes, modification times and digests. No operation remained, and every owned app and helper exited.

The replay used Accessibility input and captured six stages with matching window bounds per run. A separate foreground frame run lost focus to T3 and did not produce valid timing. These results cover the mounted delayed response and sampled live states. Continuous frame pacing and spoken VoiceOver remain unverified.

[855 and 856 walkthroughs](../../dist/native/Comparisons/855-856/index.html) · [Run evidence](../../dist/native/Comparisons/855-856/journeys.json)
