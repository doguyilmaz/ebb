# Settings saved-update review

Build **0.8.465 /711** adds the currently saved values to the in-pane review when another process changes preferences. The comparison includes both overlapping edits and changes made only by the other process. Normal draft review still uses two columns.

| Build 710 | Build 711 |
| --- | --- |
| The conflict review showed the prior values and the local draft. | It also shows **Saved now**, with the new scan location, options and exact protection rules. |
| Undoing the last local edit hid the review action while the update was pending. | **Review update** stays available, and **Use saved values** reloads the form without saving. |
| The Scanning footer described instant appearance settings. | It describes when the default location and worker count take effect. |

To compare the packaged builds, edit a scan setting without saving, then change a setting from a second client in an isolated test workspace. Attempt the first client's save to trigger the conflict. Use the same window size and appearance for both builds. With a local edit still pending, **Update draft** brings in the current saved settings and retains the deliberate edits. Check the result before committing it with **Save preferences**.

The open review continues using the same panel and save footer. Each visible value carries its column label for accessibility. The app preserves the current engine's conditional-save check.

All 30 focused Swift tests passed. The mounted baseline test used build 710's exact Settings view source. The pending-update status appeared but its review action was missing after the last edit was undone. The same test finds the action in build 711, with its painted bounds clear of Discard changes at 720 pt in both appearances. The narrow conflict fixture shows three non-overlapping path values, including a mixed-script path. Settings' four default categories still fit their viewports at 720 and 1112 pt in light and dark appearances.

The signed helper rejected a stale compare/save request and left the configuration file byte-identical. A subsequent Settings read left those bytes intact as well. A new save retained the externally added protection and worker count alongside the local scan-location edit. Both owned fixtures retained their hashes. Strict signature verification and six bound scan and duplicate scenarios passed.

The review capture uses a mounted AppKit fixture. Foreground pointer and VoiceOver interaction, display-frame pacing and whole-app resource use remain open.
