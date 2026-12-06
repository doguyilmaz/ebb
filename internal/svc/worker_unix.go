//go:build darwin || linux

package svc

import (
	"os/exec"
	"syscall"
)

func detachController(command *exec.Cmd) error {
	command.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
	return nil
}
