package sys

// ProcessIdentity includes the kernel start timestamp, so waiting for one
// service process cannot mistake a reused PID for that same process.
type ProcessIdentity struct {
	PID        int
	Executable string
	Started    uint64
	UID        uint32
}

func ProcessAt(pid int) (ProcessIdentity, bool) { return processAt(pid) }
