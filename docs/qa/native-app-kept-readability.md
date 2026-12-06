# Kept app-data readability

| Before | After | Why |
| --- | --- | --- |
| Kept-file explanation and lock use tertiary label color | System secondary label color in both appearances | The reason data is protected is useful content and must remain legible |
| Disabled checkbox says “Select … for removal” | Checkbox says “… · kept” and exposes the reason as help | Assistive technology should describe the actual protected state |

Refined `0.7.4` / `228` passes all 97 release Swift tests and strict packaged signature verification. Native QA inspected the shared editor-data row in active light and dark windows at the minimum 1200-point width. The checkbox remains disabled and unchecked; the accessible label reads `.vscode-shared · kept`, with `Shared app data · kept` as help. Its explanation is visibly clearer. Removable items keep their existing controls and selection behavior. The QA app was closed after inspection; user Preview remained open.

This is a small presentation/accessibility change. No selection, planner, protection or cleanup policy was relaxed. Visual inspection is not a formal WCAG contrast measurement or a performance/leak claim.
