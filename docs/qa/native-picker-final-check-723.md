# Verify the selected location before closing the picker

Build **0.8.477 /723** checks the exact captured location again when the user chooses **Scan location**. The picker stays open and shows **Checking this location…** while the metadata request runs. The request uses the original root identity and the available object identity. A matching response hands the original selection to the existing bound scan. The engine still verifies the identity when the scan starts.

A changed location clears the selection and asks the user to refresh and choose it again. The saved scan and the picker remain in place. If a location is offline or becomes online-only, the existing recovery text remains available in the picker. A changed selection, connection, eject or dismissal retires the outstanding request.

## Compare 722 and 723

In a sandbox, select a listed CloudStorage folder and wait until **Scan location** is enabled. Rename the selected folder and put a different folder at the same path without emitting a mount event. Then choose **Scan location**. Build 722 closes the picker and reports a saved-location error from the scan. Build 723 keeps the picker open, explains that the location changed and requires a fresh choice. [Local comparison catalog](native-comparison-catalog.md).

The signed 723 app also exercised the matching case on a separate generated folder. It completed a bound scan and recorded the exact verified identity. In the replacement case, refreshing the list did not select the different object, and Cancel returned to the earlier SampleDisk scan. The helper recorded no scan error in that run, and the saved scan metadata and tree file, original folder and replacement file retained their fingerprints. Both 723 runs recorded no cleanup operations.

## Verification

The clean build passed 35 XCTest and 23 Swift Testing cases. These include a held confirmation retired by a new selection, connection, eject or dismissal, a click from an earlier selection session, and a false success reply containing a different root identity. Focused Go server, app and walker tests passed, as did strict app signature verification and six signed bound-scan and duplicate controls.

One incremental XCTest executable crashed after its build scratch had an interrupted compile due to a source edit. The clean rebuild passed the mounted picker case and the full focused selection. The foreground fixtures use a local APFS directory under a generated CloudStorage namespace. Physical media and live provider transitions remain open.
