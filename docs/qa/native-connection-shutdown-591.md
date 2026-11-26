# Native connection shutdown

Build **0.8.345 / 591** joins the event subscription, status poll, workspace refresh, active page read and outstanding background review reads when the app quits or opens a replacement connection. Replaced review reads remain attached to the workspace until they finish. Reconnecting to the same saved scan preserves the selected paths.

Build 590's interrupted XCTest run showed an event request and a review read reaching a test URLSession after invalidation. Cancellation previously dropped the Swift task handles before the underlying work settled. A canceled client read now checks cancellation before creating a request. Closing a stream releases a full queue, cancels its HTTP request and waits for the stream producer to finish.

The 76 focused tests passed, including a full event queue, replacement of pending review reads, window cancellation during connection, reconnect and three scan-completion burst cases. The event-storm fixture now retires its connection even when setup fails.

Strict signatures passed for the desktop app and its helper. The packaged helper passed bound folder capture, rescan, replacement refusal and explicit reselection. The previous app's executable, helper and Info.plist hashes matched their values from before packaging.

Three isolated 591 launches established a loopback connection to their own bundled helper. Normal Quit closed both processes in 338, 442 and 462 ms. Three interleaved 590 runs took 409, 460 and 456 ms. These are small, idle-workspace samples taken with a 40 ms polling interval.

The serial full run completed all 317 Swift Testing cases. XCTest completed 1,015 cases with seven skips. The invalidated-session exception did not recur. Five visual tests reported 16 assertions across duplicate comparison, review, first use and Settings. A focused rerun of those five and a fresh build of the 590 checkpoint on this Mac produced identical failure messages. Those visual checks remain open.
