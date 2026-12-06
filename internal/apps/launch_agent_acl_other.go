//go:build !darwin || !cgo

package apps

const canCheckLaunchAgentACL = false

func noLaunchAgentACL(uintptr) bool { return false }
