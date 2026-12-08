//go:build !darwin && !linux

package svc

import "os/exec"

func detachController(*exec.Cmd) error { return ErrUnsupported }
