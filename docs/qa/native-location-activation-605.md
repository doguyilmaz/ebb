# Recheck a saved location when ebb becomes active

Build **0.8.359 /605** checks the saved folder identity when ebb returns to the foreground. Storage keeps the saved scan available while the check runs. If the folder is unavailable, Storage offers a connection check and a new location choice. If the same folder returns, Browse invalidates its directory cache so current rows can be read. A different object at the same path requires explicit selection.

The native client uses the existing metadata-only selection request and coalesces activation checks while one is in flight. The matching connection and saved scan must still own the response. A transient service error leaves the current location state as it was.

## Verification

- The focused suites passed 39 XCTest and 33 Swift Testing cases. A mounted desktop test posts the AppKit activation notification with a held response. The model tests verify coalescing, exact request identity, draft retention, rejection of a replacement, transient service failures and restoration of the directory cache on return. Earlier connection, eject and remount checks ran in the same selection.
- An external AppKit probe activated isolated copies of the signed 604 and 605 apps. Both opened a bound scan of an owned APFS folder. The test hid each app before renaming the folder. On return, 604 still presented the location as live. 605 showed the saved scan and **Check connection**. Returning the same directory while the app was hidden restored the live state on the next activation. A different directory created at the same path left the saved scan visible and required a new choice.
- The authored files, saved tree, metadata and history snapshot retained their hashes and modification times. The foreground fixture performed no cleanup. Both app processes and their owned helpers exited. The 605 helper separately passed the bound-scan smoke, including refusal and explicit recovery after a source replacement. Strict deep signature verification passed, and 604's application executable, helper and Info.plist retained their fingerprints.

The foreground fixture used local directory changes without mount events. Live third-party provider accounts, offline file placeholders beneath an accessible root and network-volume stalls remain separate verification work.
