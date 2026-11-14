//go:build !darwin || !cgo

package sys

func processExecutable(int) string { return "" }

func processAt(int) (ProcessIdentity, bool) { return ProcessIdentity{}, false }
