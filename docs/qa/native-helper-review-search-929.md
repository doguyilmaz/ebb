# Reviewing a background helper alongside ordinary Trash moves

In build 928, searching a removal review could leave ordinary files on screen and hide a proposed helper change. The hidden-action count treated every move to Trash as recoverable. The user could still confirm a plan that also stopped a registered service. Restoring its configuration from Trash does not restart the service.

Build 0.8.683 (929) counts runnable helper stops as part of the existing plan summary and each search result. The summary and search already traverse the plan, so the confirmation path compares two counts without rescanning the files. The file remains in the To Trash group. When a search hides a stop, the review offers **Show all to continue** and blocks both local execution and approval for a requesting client. When only ordinary Trash moves are hidden, the existing count and confirmation behavior still apply.

The footer explains conditional service stopping and file-only recovery. A helper plan requires deliberate confirmation without the default Return shortcut. A kept configuration or a historical configuration without service control leaves ordinary Trash behavior intact. In a mixed plan the permanent-deletion warning retains precedence.

## Checks

The new model test failed three assertions on build 928: the hidden helper remained confirmable, the plan lacked caution and the recovery note omitted the service. Cases on 929 cover hidden, visible and protected helpers, plus a mixed review with a permanent deletion. The mounted local and client views both exercise a 13-file plan. The test enters a search matching only the ordinary files, searches for the helper, then clears the query. It checks when the hidden-stop warning and return action appear, and verifies that the confirmation button remains at the same height within two points.

The Darwin engine tests exercise live registration revalidation at the Trash boundary with a fixture, historical service exclusion, and refusal of service control without an inspection. No personal service or file is used.

All 61 selected Swift tests passed on the final sources. The signed 929 package passed strict verification. Its helper passed 17 isolated app-inspection checks, including changed-program refusal and byte-for-byte Trash/Undo. The mounted review checks cover rendered text and layout. Physical keyboard operation and spoken VoiceOver remain open. [Compare the light and dark native sheets](../../dist/native/Comparisons/928-929/review.html).
