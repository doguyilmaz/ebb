# Apps association live acceptance

November 17, 2026; accepted native package **0.8.115 /361**, source `8162244` (documentation checkpoint `4a89e50`). This advances workstream 4; all seven parents remain open.

## Owned fixture and observations

Added four inert, owned files inside the existing SampleDisk QA home: an app-contained native-host target, a Chrome registration pointing exactly to it, binary UUID-container metadata with the exact selected-app identifier, and a document within that container. No executable was launched and no real user app/data was modified. File hashes are retained in `/tmp/ebb-apps-live-366-fixtures.json`; all four remained byte-for-byte unchanged after the journey.

- Selecting ByHost Studio QA discovered both associations. Containers showed a shortened UUID plus the exact identifier; Browser connections showed the registration filename and Google Chrome.
- The live fixture catalogue is incomplete. Both associations correctly stayed **kept**, without removal checkboxes or measured-size claims. Their evidence popovers explicitly explained the incomplete-catalogue reason. Container evidence showed the recorded identifier and location; browser evidence showed the exact app-contained program and warned that removing a registration disables its connection. Long content stayed within the scrollable popover.
- Native group expansion, row selection, evidence opening and Escape dismissal worked. Check again advanced the result-received timestamp while retaining both expanded groups and the selected container row. The observed settled captures retained the same list/header/footer layout; this is not a frame-time or first-frame guarantee.
- Review removal contained only the selected 12 KB app bundle. Neither protected association entered the plan. The final Move to Trash button remained disabled before acknowledgement. Discard review returned to the same selection and expanded groups. No removal was executed.

## Limits and next acceptance

This verifies the live **incomplete-catalogue protection** path, group/evidence presentation, recheck continuity and app-only review/discard. It does not establish eligible-association selection in a complete catalogue, saved-entry/historical flows, live Trash/Undo, large-library performance, all roots/formats, or Pearcleaner/Mole parity. Existing packaged-helper tests cover exact eligible selection and Trash/Undo independently; they do not substitute for the remaining live UI gate. Duplicate drawing and all other parent work remain open.
