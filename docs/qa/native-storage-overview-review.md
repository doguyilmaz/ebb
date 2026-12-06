# Storage after a scan

November 25, 2026. Build 440 presents the largest items alongside the Rings map. Rows display allocated size and the share represented by the matching sector. The leading swatch and the proportion bar use the sector’s branch color. The trailing icon indicates navigation for a folder or grouped result and inspection for a file. Keyboard focus on a row highlights the corresponding sector.

The cleanup summary names the number of reviewable findings and labels the size as an estimate. **Review files** opens Cleanup. The optional scan details, chart expansion and the distinction between drive capacity and scan location remain available.

[Default scan at minimum width, light](images/storage440/storage-default-1112-light.png) and [dense scan at minimum width, dark](images/storage440/storage-dense-1112-dark.png).

The focused suite passed 27 XCTest and 19 Swift Testing cases. Mounted checks cover both appearances, two window sizes, regular and dense trees, and preserve the layout without an outer scroller at the minimum size. They cover first-responder routing and focus transfer when transient window height cannot fit the list, exact folder and file routing, synthetic groups, and a rejected map from a different scan location. In the dense 240-region debug fixture, 1,000 row hover transitions had a 0.417 ms median and 0.445 ms p95 with zero geometry rebuilds. This measures synchronous hover updates. Foreground frame pacing, VoiceOver speech and the broader Storage, Browse and Cleanup redesign remain open.

The signed 440 build scanned an isolated demo home. The largest-item row for `code` opened that exact folder in Browse. Parent returned to the scan root. Review files opened Cleanup with seven findings, and the app closed without applying them. All 20 original demo files matched their hashes. The exact packaged helper passed its isolated native smoke suite. The 439 bundle’s executable, helper and version metadata matched their pre-build hashes.

The full Swift run completed with 836 XCTest cases, seven skips, zero failures and 254 passing Swift Testing cases.
