package clean

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"time"

	"github.com/doguyilmaz/ebb/internal/sys"
	"github.com/doguyilmaz/ebb/internal/volume"
)

var (
	ErrNeedsApproval = errors.New("this plan needs approval first: ebb approve <plan> or approve it in the UI")
	ErrExpired       = errors.New("this plan expired; make a new one so it reflects the disk as it is now")
)

type Trasher interface {
	Trash(path string) (string, error)
}

type Event struct {
	Item  int    `json:"item"`
	Path  string `json:"path"`
	State string `json:"state"` // running | done | refused | failed | manual
	Bytes uint64 `json:"bytes,omitempty"`
	Err   string `json:"err,omitempty"`
}

type Result struct {
	PlanID      string `json:"planId"`
	Freed       uint64 `json:"freed"`
	Done        int    `json:"done"`
	Refused     int    `json:"refused"`
	Failed      int    `json:"failed"`
	Manual      int    `json:"manual"`
	Unprocessed int    `json:"unprocessed,omitempty"`
	Ops         []Op   `json:"ops"`
}

type Executor struct {
	Env       sys.Env
	Log       *OpLog
	Trash     Trasher
	Guard     Guard
	Links     volume.Firmlinks
	AllowRoot bool
	// CheckSource can stop a batch before an item if its selected source is no longer current.
	CheckSource func(context.Context) error
	euid        func() int
}

// Execute carries out an approved plan. Every item is checked again right
// before it is touched: it must still be the same file system object the
// plan saw, regular-file metadata must match the review, it must pass the
// guard, and its owner app must not be running.
func (e *Executor) Execute(ctx context.Context, p *Plan, fn func(Event)) (Result, error) {
	res := Result{PlanID: p.ID, Unprocessed: len(p.Items), Ops: []Op{}}
	euid := e.euid
	if euid == nil {
		euid = os.Geteuid
	}
	switch {
	case euid() == 0 && !e.AllowRoot:
		return res, errors.New("ebb does not delete as root; run it as yourself")
	case e.Env.Now().After(p.Expires):
		return res, ErrExpired
	case p.NeedsApproval && !p.Approved:
		return res, ErrNeedsApproval
	}
	if fn == nil {
		fn = func(Event) {}
	}
	appSnapshot := &appProcessSnapshot{execution: true}
	var keptForService map[*appProcessProof]bool
	for i, it := range p.Items {
		if ctx.Err() != nil {
			return res, ctx.Err()
		}
		op := Op{ID: fmt.Sprintf("%s-%d", p.ID, i), PlanID: p.ID, Path: it.Path, Action: it.Action.Kind, Time: e.Env.Now(), Bytes: it.Bytes}
		if it.AppContext != nil {
			context := *it.AppContext
			op.AppContext = &context
		}
		if it.Action.Kind == "manual" {
			res.Manual++
			res.Unprocessed--
			fn(Event{Item: i, Path: it.Path, State: "manual"})
			continue
		}
		fn(Event{Item: i, Path: it.Path, State: "running"})
		if e.CheckSource != nil {
			if err := e.CheckSource(ctx); err != nil {
				return res, err
			}
		}
		if keptForService[it.application] && it.installedLaunchAgentCheck == nil {
			it.Blocked = "The selected background helper was kept. Review it again before removing the app or its data."
		}
		trashURL, err := e.runWithApplications(ctx, it, appSnapshot)
		if it.installedLaunchAgentCheck != nil && it.application != nil && err != nil {
			if keptForService == nil {
				keptForService = make(map[*appProcessProof]bool)
			}
			keptForService[it.application] = true
		}
		var refused *refusal
		switch {
		case errors.As(err, &refused):
			res.Refused++
			op.Result, op.Error = "refused", err.Error()
			fn(Event{Item: i, Path: it.Path, State: "refused", Err: err.Error()})
		case err != nil:
			res.Failed++
			op.Result, op.Error = "failed", err.Error()
			fn(Event{Item: i, Path: it.Path, State: "failed", Err: err.Error()})
		default:
			res.Done++
			res.Freed += it.Bytes
			op.Result, op.TrashURL = "done", trashURL
			if trashURL != "" {
				op.TrashIdentity, _ = trashIdentity(trashURL)
			}
			fn(Event{Item: i, Path: it.Path, State: "done", Bytes: it.Bytes})
		}
		res.Unprocessed--
		// The action has already happened. Keep its receipt even if persisting
		// history fails, so callers can report it and refresh the actual tree.
		res.Ops = append(res.Ops, op)
		if err := e.Log.Append(op); err != nil {
			res.Ops[len(res.Ops)-1].LogError = err.Error()
			return res, fmt.Errorf("cleanup stopped because its history could not be saved: %w", err)
		}
	}
	return res, nil
}

type refusal struct{ msg string }

func (r *refusal) Error() string { return r.msg }

func refuse(format string, args ...any) error { return &refusal{fmt.Sprintf(format, args...)} }

func (e *Executor) run(ctx context.Context, it Item) (string, error) {
	return e.runWithApplications(ctx, it, nil)
}

func (e *Executor) runWithApplications(ctx context.Context, it Item, appSnapshot *appProcessSnapshot) (string, error) {
	if it.Blocked != "" {
		return "", refuse("%s", it.Blocked)
	}
	if it.Action.Unload && (it.Action.Kind != "trash" || it.installedLaunchAgentCheck == nil) {
		return "", refuse("this service needs a verified application inspection and a Trash action")
	}
	real := e.Links.Real(it.Path)
	if it.Action.Kind != "empty-trash" {
		if err := e.Guard.Check(it.Path); err != nil {
			return "", refuse("%v", err)
		}
	}
	for _, name := range it.Action.Quit {
		if running(e.Env, name) {
			return "", refuse("Quit %s first", name)
		}
	}
	if it.application != nil && it.historicalLaunchAgentCheck == nil {
		// Live apps retain a fresh per-item process read. Missing-app data
		// shares only its expensive catalogue/index check across this batch;
		// namespace and running-app identities remain fresh for every item.
		snapshot := appSnapshot
		if it.application.absence == nil {
			snapshot = nil
		}
		if err := it.application.check(ctx, e.Env, snapshot); err != nil {
			return "", refuse("%v", err)
		}
	}
	dir, err := filepath.EvalSymlinks(filepath.Dir(real))
	if err != nil {
		return "", refuse("no longer exists")
	}
	if sys.Sandboxed(e.Env) && it.Action.Kind != "command" {
		home, homeErr := filepath.EvalSymlinks(e.Env.Home())
		// Resolve the parent, not a leaf link being removed: /tmp and
		// /private/tmp can name the same home, while a parent inside that
		// home can also redirect outside it. Empty Trash enters its target
		// directory, so that action must resolve the final component too.
		target := filepath.Join(dir, filepath.Base(real))
		var targetErr error
		if it.Action.Kind == "empty-trash" {
			target, targetErr = filepath.EvalSymlinks(target)
		}
		if homeErr != nil || targetErr != nil || !within(canonical(target), canonical(home)) {
			return "", refuse("sandboxed sessions only change files inside %s", e.Env.Home())
		}
	}
	parent, err := os.OpenRoot(dir)
	if err != nil {
		return "", refuse("no longer exists")
	}
	defer parent.Close()
	name := filepath.Base(real)
	fi, err := parent.Lstat(name)
	if err != nil {
		return "", refuse("no longer exists")
	}
	if !same(fi, it) {
		return "", refuse("changed since the plan was made")
	}
	if it.fileVersion != nil && !it.fileVersion.Matches(fi) {
		return "", refuse("file changed since the plan was made; review it again before removal")
	}
	if it.duplicate != nil {
		if !it.duplicate.target.Matches(fi) {
			return "", refuse("duplicate copy changed since its content was checked; search again before removal")
		}
		if err := it.duplicate.keep.Check(e.Links.Real(it.duplicate.keepPath)); err != nil {
			return "", refuse("the copy selected to stay changed or is no longer available; no duplicate is removed")
		}
	}
	if it.folderDuplicate != nil {
		if it.Action.Kind != "trash" {
			return "", refuse("folder duplicates must use the Trash")
		}
		if err := it.folderDuplicate.CheckTarget(ctx, it.Path); err != nil {
			return "", refuse("folder duplicate changed or expired: %v", err)
		}
	}
	serviceMayHaveStopped := false
	if it.historicalLaunchAgentCheck != nil {
		if it.Action.Kind != "trash" || it.Action.Unload {
			return "", refuse("a leftover LaunchAgent configuration must use Trash without service changes")
		}
		if err := it.historicalLaunchAgentCheck(ctx); err != nil {
			return "", refuse("the background helper configuration was kept: %v", err)
		}
	} else if it.installedLaunchAgentCheck != nil {
		if it.Action.Kind != "trash" || !it.Action.Unload || it.application == nil {
			return "", refuse("this background helper needs an application and a reviewed Trash action")
		}
		serviceMayHaveStopped, err = it.installedLaunchAgentCheck(ctx)
		if err == nil {
			err = it.application.check(ctx, e.Env, nil)
		}
		if err != nil {
			return "", launchAgentTrashRefusal(serviceMayHaveStopped, err)
		}
	}
	if it.historicalLaunchAgentCheck != nil || it.installedLaunchAgentCheck != nil {
		// A registration read can take time. Recheck the opened parent
		// and exact file version before forwarding the URL to native Trash.
		currentParent, parentErr := os.Stat(dir)
		originalParent, rootErr := parent.Stat(".")
		current, fileErr := parent.Lstat(name)
		if ctx.Err() != nil || parentErr != nil || rootErr != nil || !os.SameFile(currentParent, originalParent) ||
			fileErr != nil || !same(current, it) || it.fileVersion == nil || !it.fileVersion.Matches(current) {
			return "", launchAgentTrashRefusal(serviceMayHaveStopped, errors.New("the file could not be verified again after the registration check"))
		}
	}
	switch it.Action.Kind {
	case "delete":
		// Move the verified entry to a private name first, then check that
		// what moved is still the planned object: nothing swapped in after
		// the check above can be deleted by mistake.
		tmp := ".ebb-delete-" + newID()
		if err := parent.Rename(name, tmp); err != nil {
			return "", err
		}
		moved, err := parent.Lstat(tmp)
		if err != nil || !same(moved, it) {
			_ = parent.Rename(tmp, name)
			return "", refuse("changed while being removed")
		}
		if err := parent.RemoveAll(tmp); err != nil {
			// What is left goes back under its own name: under the private one
			// neither the person nor a rule would find it again.
			if parent.Rename(tmp, name) != nil {
				return "", fmt.Errorf("%w (what is left is in %s)", err, filepath.Join(dir, tmp))
			}
			var pe *os.PathError
			if errors.As(err, &pe) {
				err = pe.Err
			}
			return "", fmt.Errorf("could not remove all of it: %w", err)
		}
		return "", nil
	case "trash":
		url, err := e.Trash.Trash(filepath.Join(dir, name))
		if err != nil && serviceMayHaveStopped {
			return "", fmt.Errorf("the service may have stopped, but moving its configuration to Trash failed: %w", err)
		}
		return url, err
	case "empty-trash":
		return "", e.emptyTrash(real)
	case "command":
		cctx, cancel := context.WithTimeout(ctx, 10*time.Minute)
		defer cancel()
		if len(it.Command) == 0 {
			return "", errors.New("no command to run")
		}
		// Tools read project config from their working folder (yarnPath, a
		// bunfig cache dir), so they never run where ebb was started. bun pm
		// refuses to run outside a project, so the folder holds an empty one.
		cwd, err := os.MkdirTemp("", "ebb-run-")
		if err != nil {
			return "", err
		}
		defer os.RemoveAll(cwd)
		if err := os.WriteFile(filepath.Join(cwd, "package.json"), []byte("{}\n"), 0o600); err != nil {
			return "", err
		}
		_, err = e.Env.Run(cctx, cwd, it.Command[0], it.Command[1:]...)
		var exit *exec.ExitError
		if errors.As(err, &exit) {
			if line, _, _ := strings.Cut(strings.TrimSpace(string(exit.Stderr)), "\n"); line != "" {
				return "", fmt.Errorf("%s: %s", it.Command[0], line)
			}
		}
		return "", err
	}
	return "", fmt.Errorf("unknown action %q", it.Action.Kind)
}

func launchAgentTrashRefusal(serviceMayHaveStopped bool, err error) error {
	if serviceMayHaveStopped {
		return refuse("the background helper configuration was kept and the service may have stopped: %v", err)
	}
	return refuse("the background helper configuration was kept: %v", err)
}

// emptyTrash removes the Trash's contents, each entry checked by the guard.
func (e *Executor) emptyTrash(dir string) error {
	root, err := os.OpenRoot(dir)
	if err != nil {
		return err
	}
	defer root.Close()
	des, err := os.ReadDir(dir)
	if err != nil {
		return err
	}
	var errs []error
	for _, de := range des {
		if err := e.Guard.Check(filepath.Join(dir, de.Name())); err != nil {
			errs = append(errs, err)
			continue
		}
		if err := root.RemoveAll(de.Name()); err != nil {
			errs = append(errs, err)
		}
	}
	return errors.Join(errs...)
}

func same(fi os.FileInfo, it Item) bool {
	st, ok := fi.Sys().(*syscall.Stat_t)
	return ok && int64(st.Dev) == it.Dev && st.Ino == it.Ino
}
