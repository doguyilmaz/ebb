package clean

import (
	"context"
	"errors"
	"path/filepath"
	"testing"

	"github.com/doguyilmaz/ebb/internal/finding"
)

func TestExecuteReportsFreeSpaceAroundPermanentRemoval(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "cache")
	mkfile(t, filepath.Join(target, "f"), 1<<20)
	ex := executor(env)
	free := uint64(10 << 30)
	ex.space = func(string) (volumeSpace, error) {
		space := volumeSpace{volume: 7, free: free}
		free += 3 << 20
		return space, nil
	}
	res, err := ex.Execute(context.Background(), planFor(t, env, target, finding.Regenerable), nil)
	if err != nil || res.Space == nil || res.Space.Gained != 3<<20 || res.Space.FreeBefore != 10<<30 {
		t.Fatalf("%+v %+v %v", res, res.Space, err)
	}
}

func TestExecuteLeavesFreeSpaceOutWhenNothingWasRemovedForGood(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "c")
	mkfile(t, filepath.Join(target, "f"), 1<<20)
	ex := executor(env)
	reads := 0
	ex.space = func(string) (volumeSpace, error) {
		reads++
		return volumeSpace{volume: 7, free: 1 << 30}, nil
	}
	f := findingFor(target, finding.Caution, finding.Action{Kind: "trash"})
	p, err := planner(env, f).Plan(Request{FindingIDs: []string{f.ID}})
	if err != nil {
		t.Fatal(err)
	}
	p.Approved = true
	res, err := ex.Execute(context.Background(), p, nil)
	if err != nil || res.Done != 1 || res.Space != nil || reads != 0 {
		t.Fatalf("%+v %+v reads=%d %v", res, res.Space, reads, err)
	}
}

func TestExecuteLeavesFreeSpaceOutWhenTheVolumeCannotBeRead(t *testing.T) {
	env, home := sandboxEnv(t)
	target := filepath.Join(home, "w", "cache")
	mkfile(t, filepath.Join(target, "f"), 1<<20)
	ex := executor(env)
	ex.space = func(string) (volumeSpace, error) { return volumeSpace{}, errors.New("unreadable") }
	res, err := ex.Execute(context.Background(), planFor(t, env, target, finding.Regenerable), nil)
	if err != nil || res.Done != 1 || res.Space != nil {
		t.Fatalf("%+v %+v %v", res, res.Space, err)
	}
}
