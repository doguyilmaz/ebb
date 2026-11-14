package state

import (
	"errors"
	"os"
	"sync"
)

var (
	ErrLeaseBusy        = errors.New("the state is reserved by another operation")
	ErrLeaseUnsupported = errors.New("state leases are unsupported on this platform")
)

const ServiceTransitionCapability = "service-transition-v1"
const ServiceTransitionLock = "service-transition.lock"

// Lease is an OS-owned advisory lock. Close releases ownership; the file is
// deliberately retained so later owners lock the same filesystem object.
type Lease struct {
	file *os.File
	once sync.Once
	err  error
}

func (l *Lease) Close() error {
	l.once.Do(func() { l.err = l.file.Close() })
	return l.err
}
