//go:build !darwin || !cgo

package apps

// Privileged app removal stays manual where no native permission check exists.
func CanTrashBundle(string) bool { return false }
