//go:build !darwin || !cgo

package sys

func processExecutable(int) string { return "" }
