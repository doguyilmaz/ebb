package sys

import (
	"os"
	"path/filepath"
)

// Responsibility is what macOS asks about when this process reads protected
// folders: launchd starts the service on its own, so macOS asks about ebb (its
// app when it runs from one); in a terminal it asks about the terminal.
type Responsibility struct {
	Kind string // app, binary or terminal
	Path string // the app or binary
	Name string // the terminal, when it says which one it is
}

func Responsible(env Env) Responsibility {
	exe, _ := os.Executable()
	if real, err := filepath.EvalSymlinks(exe); err == nil {
		exe = real
	}
	ppid := os.Getppid()
	parent := ""
	if ppid != 1 && AppBundlePath(exe) != "" {
		parent = processExecutable(ppid)
	}
	return responsibleWithParent(ppid, exe, env.Getenv("TERM_PROGRAM"), parent)
}

var terminals = map[string]string{
	"Apple_Terminal": "Terminal", "iTerm.app": "iTerm", "vscode": "Visual Studio Code", "WarpTerminal": "Warp",
	"ghostty": "Ghostty", "WezTerm": "WezTerm", "Hyper": "Hyper", "Tabby": "Tabby", "zed": "Zed",
}

func responsible(ppid int, exe, termProgram string) Responsibility {
	return responsibleWithParent(ppid, exe, termProgram, "")
}

func responsibleWithParent(ppid int, exe, termProgram, parentExecutable string) Responsibility {
	bundle := AppBundlePath(exe)
	if bundle != "" && (ppid == 1 || AppBundlePath(parentExecutable) == bundle && filepath.Base(filepath.Dir(parentExecutable)) == "MacOS") {
		return Responsibility{Kind: "app", Path: bundle}
	}
	if ppid != 1 {
		return Responsibility{Kind: "terminal", Name: terminals[termProgram]}
	}
	return Responsibility{Kind: "binary", Path: exe}
}
