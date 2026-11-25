# Keep a custom scan folder out of cleanup

Build **0.8.271 /517** adds **Keep this folder out of cleanup** to the native folder picker. The checkbox defaults to off. It is available on engines that can verify a scan location and compare saved settings before updating them. The rule appears in **Settings → Protection**.

Choosing a protected scan verifies the selected folder, reads the current settings and saves a literal folder rule. The scan starts with the verified location identity after confirmation. An existing exact rule needs no rewrite. If the settings changed or the rule could not be confirmed, the scan waits for a new selection. A confirmed rule stays saved if admission of the subsequent scan fails.

## Verification

- Swift connection tests check request order and payloads, literal escaping, preservation of an unrelated settings draft, the unchecked path, an existing rule, a save conflict, an unconfirmed response and a connection change during the save.
- The AppKit layout test checks full control bounds and the unchecked default in light and dark appearances. The text and checkbox occupy separate rows.
- In an isolated native launch, the open panel started unchecked and the complete hint fit above the action buttons. Selecting `Workshop [A]` with the checkbox checked completed a bound scan and displayed the exact folder path under **Folders to keep**. The same rule was present in the on-disk settings. Both fixture files were unchanged and the operation history was empty.
- The signed helper successfully scanned a folder named `Contract [A]` with the selected root identity. A saved rule blocked its child and the parent containing it. The `Contract A` sibling stayed eligible for review. A stale settings write was refused and both fixture files kept their original contents. The fixture discarded its reviews without executing them.
- The complete Swift package passed 1,225 checks with seven additional fixture-dependent skips. The release package passed deep signature verification and the comparison package 516 retained its recorded hashes.

The checkbox covers explicit local folder selections. Live provider transitions, automatic identification of unmarked sync roots and external-storage latency are still open.
