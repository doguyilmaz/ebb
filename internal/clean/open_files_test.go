package clean

import (
	"context"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"reflect"
	"slices"
	"strings"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestParseOpenFilesDecodesNamesAndSkipsItsOwnProcess(t *testing.T) {
	out := fmt.Sprintf("p41\ncTool Helper\nfcwd\nn/Users/a/Library/Caches/\\xc3\\x96n \\\\x/a b\nf5\nn->0x1f\np%d\ncebb\nf3\nn/Users/a/own\np77\nf9\nn/Users/a/Library/Logs/tool/log\n", os.Getpid())
	want := []openFile{
		{path: "/Users/a/Library/Caches/Ön \\x/a b", command: "Tool Helper"},
		{path: "/Users/a/Library/Logs/tool/log"},
	}
	if got := parseOpenFiles([]byte(out), os.Getpid()); !reflect.DeepEqual(got, want) {
		t.Fatalf("%+v", got)
	}
}

func TestUnownedFolderInUseIsLeftAlone(t *testing.T) {
	unowned := finding.Action{Kind: "delete", Unowned: true}
	for name, tc := range map[string]struct {
		action finding.Action
		lsof   func(target string) ([]byte, error)
		want   string
		reads  int
		file   bool
	}{
		"open file inside": {action: unowned, reads: 2, want: "Tool Helper has files open in this folder", lsof: func(target string) ([]byte, error) {
			return []byte("p41\ncTool Helper\nf7\nn" + target + "/db/index\n"), nil
		}},
		"reading that also reports an error": {action: unowned, reads: 2, want: "A running process has files open in this folder", lsof: func(target string) ([]byte, error) {
			return []byte("p41\nf7\nn" + target + "\n"), errors.New("exit status 1")
		}},
		"open log file": {action: unowned, reads: 2, want: "Tool has this file open", file: true, lsof: func(target string) ([]byte, error) {
			return []byte("p41\ncTool\nf7\nn" + target + "\n"), nil
		}},
		"neighbour with the same prefix": {action: unowned, reads: 2, lsof: func(target string) ([]byte, error) {
			return []byte("p41\ncTool\nf7\nn" + target + "-old/db\n"), nil
		}},
		"reading failed": {action: unowned, reads: 2, lsof: func(string) ([]byte, error) { return nil, errors.New("not found") }},
		"named cache": {action: finding.Action{Kind: "delete"}, lsof: func(target string) ([]byte, error) {
			return []byte("p41\ncTool\nf7\nn" + target + "/db\n"), nil
		}},
	} {
		t.Run(name, func(t *testing.T) {
			env, home := sandboxEnv(t)
			target := filepath.Join(home, "Library", "Caches", "tool")
			if tc.file {
				mkfile(t, target, 1<<10)
			} else {
				mkfile(t, filepath.Join(target, "db", "index"), 1<<10)
			}
			mkfile(t, filepath.Join(home, "Library", "Caches", "other", "f"), 1<<10)
			resolved, err := filepath.EvalSymlinks(target)
			if err != nil {
				t.Fatal(err)
			}
			reads := 0
			env.RunFn = func(_, name string, _ ...string) ([]byte, error) {
				if name != "/usr/sbin/lsof" {
					return nil, errors.New("not running")
				}
				reads++
				return tc.lsof(resolved)
			}
			first := findingFor(target, finding.Regenerable, tc.action)
			second := findingFor(filepath.Join(home, "Library", "Caches", "other"), finding.Regenerable, tc.action)
			p, err := planner(env, first, second).Plan(Request{FindingIDs: []string{first.ID, second.ID}, Source: "cli"})
			if err != nil {
				t.Fatal(err)
			}
			p.Approved = true
			item := slices.IndexFunc(p.Items, func(it Item) bool { return it.Path == target })
			if blocked := p.Items[item].Blocked; (tc.want == "") != (blocked == "") || !strings.Contains(blocked, tc.want) {
				t.Fatalf("blocked = %q", blocked)
			}
			p.Items[item].Blocked = ""
			res, err := executor(env).Execute(context.Background(), p, nil)
			kept := tc.want != ""
			if err != nil || exists(target) != kept || (kept && !strings.Contains(res.Ops[item].Error, tc.want)) || reads != tc.reads {
				t.Fatalf("reads=%d %+v %v", reads, res, err)
			}
		})
	}
}
