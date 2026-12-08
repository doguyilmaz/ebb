package clean

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/doguyilmaz/ebb/internal/apps"
	"github.com/doguyilmaz/ebb/internal/sys"
)

type appProcessProof struct {
	path, resolved, name string
	identity             fileID
	absence              *apps.AbsentApplication
}

func readAppProcessProof(path, name string) (*appProcessProof, error) {
	resolved, err := filepath.EvalSymlinks(path)
	if err != nil {
		return nil, errors.New("application location could not be verified")
	}
	info, err := os.Stat(resolved)
	if err != nil || !info.IsDir() {
		return nil, errors.New("application location could not be verified")
	}
	id, ok := idOf(resolved, true)
	if !ok {
		return nil, errors.New("application identity could not be verified")
	}
	return &appProcessProof{path: path, resolved: resolved, name: name, identity: id}, nil
}

type appProcessSnapshot struct {
	read        bool
	list        []sys.ProcessIdentity
	err         error
	directories map[string]fileID
	absences    map[*apps.AbsentApplication]error
	execution   bool
	open        openFiles
}

func (p *appProcessProof) check(ctx context.Context, env sys.Env, snapshot *appProcessSnapshot) error {
	if p.absence != nil {
		if snapshot == nil {
			snapshot = &appProcessSnapshot{execution: true}
		}
		if snapshot.absences == nil {
			snapshot.absences = map[*apps.AbsentApplication]error{}
		}
		if err, checked := snapshot.absences[p.absence]; checked {
			if err != nil {
				return err
			}
			if snapshot.execution {
				return p.absence.CheckRunningApplications(ctx)
			}
			return p.absence.CheckLocation(ctx)
		}
		err := p.absence.Revalidate(ctx)
		snapshot.absences[p.absence] = err
		return err
	}
	current, err := filepath.EvalSymlinks(p.path)
	if err != nil || current != p.resolved {
		return errors.New("application location changed; review it again")
	}
	id, ok := idOf(current, true)
	if !ok || id != p.identity {
		return errors.New("application changed; review it again")
	}
	if snapshot == nil {
		snapshot = &appProcessSnapshot{}
	}
	if !snapshot.read {
		snapshot.list, snapshot.err = sys.Processes(ctx, env)
		snapshot.read = true
	}
	processes, err := snapshot.list, snapshot.err
	if err != nil {
		return fmt.Errorf("could not check running applications: %w", err)
	}
	for _, process := range processes {
		if err := ctx.Err(); err != nil {
			return err
		}
		if !filepath.IsAbs(process.Executable) {
			return errors.New("a running application has an unverified executable location")
		}
		if within(process.Executable, p.resolved) {
			return fmt.Errorf("Quit %s first", p.name)
		}
		// The kernel may spell an executable through an alias. Only app
		// ancestors need identity reads; names of unrelated executables do not.
		for parent := filepath.Dir(process.Executable); parent != "/"; parent = filepath.Dir(parent) {
			if strings.EqualFold(filepath.Ext(parent), ".app") {
				if snapshot.directories == nil {
					snapshot.directories = map[string]fileID{}
				}
				id, read := snapshot.directories[parent]
				if !read {
					id, _ = idOf(parent, true)
					snapshot.directories[parent] = id
				}
				if id == p.identity {
					return fmt.Errorf("Quit %s first", p.name)
				}
			}
		}
	}
	return nil
}
