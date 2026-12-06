# Retain the reviewed duplicate paths after cleanup

Build **0.8.368 /614** keeps two scopes in the completed duplicate review. **Results** shows the actual actions and their outcomes. **Left out of cleanup** shows the locations the original review excluded. Returning with Escape restores the Results control. Recorded paths describe the review decision and make no claim about later filesystem changes.

The result transition replaces the proposed rows with outcome rows in the existing viewport. The initial foreground comparison found an unprocessed file still labelled **Move to Trash**. After replacing the result viewport's identity at completion, the same file reads **Not processed** as soon as the result opens.

New duplicate history receipts carry a count and a location availability flag. Ebb saves one private location record for the entire review. Undo receipts point to the same record. The helper makes the paths available only to the local owner, and the native client checks the review identity and count before displaying the response. Legacy receipts retain their previous presentation. If the record cannot be saved or exceeds 8 MiB, the completed result can still use the open review's paths and history states that the locations could not be saved. Optional record errors do not change the file actions or their receipts.

## Verification

- The Go tests cover exact selected targets, retained-path identity and ordering, a cancellation after the first completed action, a failed optional record write, and matching Undo metadata. The HTTP tests verify access with the machine token and refusal of anonymous, incorrect and paired tokens.
- All Go packages and the affected clean, app and server race suites passed. The generated TypeScript contract passed type checking and all 91 web tests passed.
- The focused native run reported 187 XCTest cases with one packaged-helper skip and zero failures, plus 49 passing Swift Testing cases. The packaged-helper case ran separately against the signed 614 helper. Its owned exact PNG and PDF fixture read the four paths left out of the same review from the history endpoint. Both retained pairs kept their bytes, and Undo restored both selected copies and preserved the history link.
- Two foreground Argent replays passed all 34 steps with an injected partial response. Each saw one moved file, one refused file and one not processed. Both retained paths were available through the result and its history receipt. The real helper verified disk effects independently of the injected UI response.
- Build 614 passed strict code signature verification. The build 613 executable, helper and Info.plist retained their checksums. Removed 1.71 GiB of build and verification scratch after all owning processes exited.
