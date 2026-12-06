//go:build !darwin && !linux

package state

import "os"

func (l *Lease) ChildFile() (*os.File, error)         { return nil, ErrLeaseUnsupported }
func AdoptExclusiveLease(string, int) (*Lease, error) { return nil, ErrLeaseUnsupported }
