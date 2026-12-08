//go:build !darwin && !linux

package state

func TryLease(string) (*Lease, error) { return nil, ErrLeaseUnsupported }

func TrySharedLease(string) (*Lease, error) { return nil, ErrLeaseUnsupported }
