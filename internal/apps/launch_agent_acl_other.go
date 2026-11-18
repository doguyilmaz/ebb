//go:build !darwin || !cgo

package apps

func noLaunchAgentACL(uintptr) bool { return false }
