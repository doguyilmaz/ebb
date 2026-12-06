package fsevents

import "context"

// FlushRequest asks to observe a private synchronization marker. Done receives
// true only after that marker's batch has reached the consumer. Callers must
// provide a cancellable context and a buffered response channel.
// FSEvents is advisory, so this does not prove a globally current snapshot.
type FlushRequest struct {
	Context context.Context
	Done    chan bool
}

// Event says that something in the folder at Path changed.
type Event struct {
	Path  string
	Flags uint32
	ID    uint64
}

// Flags from FSEvents that change what an event means.
const (
	MustScanSubDirs = 0x00000001 // changes below Path were coalesced: list everything under it again
	UserDropped     = 0x00000002 // the stream lost events; the history on disk may still have them
	KernelDropped   = 0x00000004
	IDsWrapped      = 0x00000008
	HistoryDone     = 0x00000010 // the replay of past events is over; what follows is live
	RootChanged     = 0x00000020
	Mount           = 0x00000040
	Unmount         = 0x00000080
)

// Lost reports whether events were dropped from the stream. Whether an incremental update can still be
// trusted depends on which: after UserDropped the history on disk usually has what the stream missed.
func Lost(flags uint32) bool { return flags&(UserDropped|KernelDropped|IDsWrapped|RootChanged) != 0 }
